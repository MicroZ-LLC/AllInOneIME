import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum ClipboardHistoryShared {
    static let recorder: ClipboardRecorder = {
        let recorder = ClipboardRecorder(source: SystemClipboard(), store: ClipboardHistoryStore(), secureInput: { SecureInput.isOn },
                                         frontmostApp: { NSWorkspace.shared.frontmostApplication?.bundleIdentifier })
        recorder.readLimit = 3
        return recorder
    }()
    static let noteShownKey = "clipboardHistoryNoteShown"
    static let privacyPage = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")!
    static var isolated = false
    private static var timer: Timer?
    static var keptLater: () -> Void = {}
    private static var applied: (on: Bool, limit: Int)?
    private static var settingsSettled: () -> Bool = { true }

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

    static func tick(quick: Bool = false) {
        guard let config = LiveConfig.currentIfValid else { return }
        let settled = settingsSettled()
        if settled { apply(config) }
        guard config.clipboardHistoryOn || !settled else { return }
        if recorder.poll(limit: config.clipboardHistoryKept, quick: quick, waiting: !settled) == .recorded {
            log.debug("clipboard history: a copy recorded (\(recorder.store.items.count, privacy: .public) kept)")
        }
    }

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

    static func clear() {
        recorder.store.clear()
        recorder.forget()
    }

    static var access: ClipboardAccess { SystemClipboard().access }

    static var practice: () -> [ClipboardHistoryItem]? = { nil }

    static var services: ClipboardHistoryServices {
        guard !isolated else { return ClipboardHistoryServices() }
        return ClipboardHistoryServices(
            state: { MainActor.assumeIsolated { practice() != nil || access == .allowed ? .recording : .notAllowed } },
            items: {
                MainActor.assumeIsolated {
                    if let items = practice() { return items }
                    tick(quick: true)
                    return recorder.store.items
                }
            },
            canPassPasteKey: { AXIsProcessTrusted() },
            firstShowing: {
                guard MainActor.assumeIsolated({ practice() == nil }), !UserDefaults.standard.bool(forKey: noteShownKey) else { return false }
                UserDefaults.standard.set(true, forKey: noteShownKey)
                return true
            },
            openPermission: { MainActor.assumeIsolated { openPrivacyPage() } },
            imageData: { id in MainActor.assumeIsolated { recorder.store.imageData(id) } },
            imageFile: { id in MainActor.assumeIsolated { recorder.store.imageFile(id) } },
            clipboardIsNewest: { MainActor.assumeIsolated { practice() == nil && recorder.clipboardIsNewest } })
    }

    static func keptImage(thumbnail path: String) -> (image: ClipboardHistoryImage, file: URL)? {
        isolated ? nil : recorder.store.image(thumbnail: path)
    }

    static func openPrivacyPage() {
        NSWorkspace.shared.openWithoutWaiting(privacyPage)
    }
}
