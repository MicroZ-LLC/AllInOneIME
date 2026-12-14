import AllInOneIMECore
import AllInOneIMEMac
import AppKit

/// Clipboard history on this Mac (the core's Session/ClipboardHistory.swift is the panel ⌃V shows): a look at the
/// clipboard's change count each second, cheap enough to run all day (its data read only after a change, and only while
/// Paste from Other Apps allows it without asking: `ClipboardRecorder`); the history's file (`ClipboardHistoryStore`),
/// trimmed at once to a lower limit and deleted as the history is turned off or cleared; what each field's session asks
/// of it (`services`). Main thread only.
@MainActor
enum ClipboardHistoryShared {
    /// The recorder, over the general pasteboard and the user's file (the self-test's never touches either: it gives its
    /// sessions a history of its own).
    /// What was copied is read off the main thread (`ClipboardRecorder.readLimit`): Excel, a remote desktop or a large
    /// image hand their data over only as it is read, and can take seconds to.
    static let recorder: ClipboardRecorder = {
        let recorder = ClipboardRecorder(source: SystemClipboard(), store: ClipboardHistoryStore(), secureInput: { SecureInput.isOn },
                                         frontmostApp: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier })
        recorder.readLimit = 3
        return recorder
    }()
    /// Where the first showing's note is remembered (the input method's defaults).
    static let noteShownKey = "clipboardHistoryNoteShown"
    /// System Settings → Privacy & Security → Paste from Other Apps.
    static let privacyPage = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")!
    /// The self-test's: its sessions have no history unless a check gives one (`AllInOneIMEInputController.services`),
    /// and nothing here reads the user's clipboard or file.
    static var isolated = false
    private static var timer: Timer?
    /// Told when an image made ready off the main thread is kept after the look that found it
    /// (`ClipboardRecorder.keptLater`): an open ⌃V panel shows its row (`SessionServices.wireUI`).
    static var keptLater: () -> Void = {}
    /// The switch and the limit last applied.
    private static var applied: (on: Bool, limit: Int)?
    /// Whether the config `LiveConfig.currentIfValid` gives is the file as it is now: not while a change to a large one
    /// is still being read off the main thread (`start`'s `settled`).
    private static var settingsSettled: () -> Bool = { true }

    /// Starts looking, once a second, at launch; and at each paste of ours (`TerminalPaste`): before its write, and its
    /// put back marked as looked at (`ClipboardRecorder.putBack`). `settled`: whether the config file as last read is
    /// the file as it is now (the input method's `LiveConfig.latest`; always, by default).
    static func start(settled: @escaping () -> Bool = { true }) {
        guard timer == nil else { return }
        settingsSettled = settled
        TerminalPaste.lookBeforeWrite = { tick() }
        TerminalPaste.didPutBack = { recorder.putBack(at: $0, asAt: $1) }
        recorder.keptLater = { keptLater() }
        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { tick() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The settings as they are now (turned off: the history deleted; a lower limit: the oldest dropped), then, while it's
    /// on, a copy since the last look recorded. Nothing at all while the config file doesn't parse (`currentIfValid`): its
    /// defaults would trim the history to 20, or turn on one the user turned off. Its file is written off the main thread,
    /// an image made ready there. `quick`: for ⌃V's panel, which never waits for it (`ClipboardRecorder.poll(limit:quick:)`:
    /// an image ready by then kept at once; one still being made ready kept, and the panel shown anew, once it is).
    /// While a change to the config file is still being read (`settingsSettled`), the settings as they were may be the
    /// ones the user has just changed (the history turned off in Settings, which applied that at once): nothing is
    /// applied or recorded by them, a copy made meanwhile is looked at once the file is in (`ClipboardRecorder.poll`'s
    /// `waiting`), one during secure input skipped as ever.
    static func tick(quick: Bool = false) {
        guard let config = LiveConfig.currentIfValid else { return }
        let settled = settingsSettled()
        if settled { apply(config) }
        guard config.clipboardHistoryOn || !settled else { return }
        if recorder.poll(limit: config.clipboardHistoryKept, quick: quick, waiting: !settled) == .recorded {
            log.debug("clipboard history: a copy recorded (\(recorder.store.items.count, privacy: .public) kept)")
        }
    }

    /// `config`'s switch and limit, once each time they change. Turned on again: only a copy made from then on is recorded.
    static func apply(_ config: Config) {
        let now = (on: config.clipboardHistoryOn, limit: config.clipboardHistoryKept)
        guard applied.map({ $0 != now }) ?? true else { return }
        let wasOff = applied?.on == false
        applied = now
        if now.on {
            if wasOff { recorder.forget() }
            recorder.store.trim(to: now.limit)
        } else {
            clear()
            log.notice("clipboard history: off, deleted")
        }
    }

    /// Clear History, or the history turned off: the file deleted; what's on the clipboard now isn't recorded again at the
    /// next look, only a later copy (`ClipboardRecorder.forget`).
    static func clear() {
        recorder.store.clear()
        recorder.forget()
    }

    /// Whether it may read the clipboard without asking now (as Settings says it).
    static var access: ClipboardAccess { SystemClipboard().access }

    /// What a field's session asks: whether it records (Paste from Other Apps' Allow), the history with a copy made since
    /// the last look, Accessibility (the app's paste key posted for an image and ⌃V again, asked without asking), the first
    /// showing's note (once on this Mac), the privacy page, a kept image's data (a command reads it), whether the clipboard
    /// holds the newest copy still.
    static var services: ClipboardHistoryServices {
        guard !isolated else { return ClipboardHistoryServices() }
        return ClipboardHistoryServices(
            state: { MainActor.assumeIsolated { access == .allowed ? .recording : .notAllowed } },
            items: {
                MainActor.assumeIsolated {
                    tick(quick: true)
                    return recorder.store.items
                }
            },
            canPassPasteKey: { AXIsProcessTrusted() },
            firstShowing: {
                guard !UserDefaults.standard.bool(forKey: noteShownKey) else { return false }
                UserDefaults.standard.set(true, forKey: noteShownKey)
                return true
            },
            openPermission: { MainActor.assumeIsolated { openPrivacyPage() } },
            imageData: { id in MainActor.assumeIsolated { recorder.store.imageData(id) } },
            imageFile: { id in MainActor.assumeIsolated { recorder.store.imageFile(id) } },
            clipboardIsNewest: { MainActor.assumeIsolated { recorder.clipboardIsNewest } })
    }

    /// The kept image a panel row's thumbnail stands for, and its file (`ImagePreview`, the panel's larger picture of it);
    /// none in the self-test's isolation, whose checks give their own.
    static func keptImage(thumbnail path: String) -> (image: ClipboardHistoryImage, file: URL)? {
        isolated ? nil : recorder.store.image(thumbnail: path)
    }

    /// Paste from Other Apps, in System Settings.
    static func openPrivacyPage() {
        NSWorkspace.shared.open(privacyPage)
    }
}
