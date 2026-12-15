import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

/// `@reply` and screenshots in a draft, the Mac's side (the logic is the core's: `Composer+Reply.swift`, `ScreenText`,
/// `Reply.swift`, the session's `SessionTasks.recognize`): the clipboard as ⌃V finds it, the text around the caret through
/// IMK, Vision warmed up when a draft starts with an image on the clipboard, and the custom commands a built-in took the
/// name of, renamed once.
extension AllInOneIMEInputController {
    /// The clipboard as a draft takes it (`ClipboardContent`, `SystemClipboard.content`): its text first, else a PNG or
    /// TIFF image; nothing for what password managers mark as concealed or transient, and when pasting from other apps is
    /// denied to this one. Without `imageData`, an image is told by the clipboard's types alone, its data never read
    /// (`.image` with none: clipboard history's first row). Read at once: the self-test's pasteboards; the input method
    /// reads the clipboard off the main thread (`readClipboardAfterKey`).
    static func clipboardContent(_ pasteboard: NSPasteboard, imageData: Bool = true) -> ClipboardContent {
        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny { return .none }
        return SystemClipboard(name: pasteboard.name).content(imageData: imageData)
    }

    /// The longest ⌃V's read of the clipboard is waited for (macOS may ask the user first whether it may be read): past it,
    /// nothing usable.
    static let clipboardReadLimit: TimeInterval = 30

    /// The clipboard for a draft (`Effect.readClipboard`; `id` below 0: ⌃V opening clipboard history, an image told by its
    /// types alone), once the key has been answered: if macOS asks whether this may read the clipboard, the app isn't
    /// left waiting for the key (and doesn't paste on its own meanwhile). Nothing is read during secure input, nor where
    /// pasting from other apps is denied. Read off the main thread (`ClipboardReader`): an app may hand its data over only
    /// as it is read, and slowly (Excel, a remote desktop, a large image). The self-test's own (`readClipboard`,
    /// `peekClipboard`) at once.
    @MainActor
    func readClipboardAfterKey(id: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard !services.secureInputActive() else { return clipboardRead(.none, id: id) }
            if let own = id < 0 ? peekClipboard : readClipboard { return clipboardRead(own(), id: id) }
            let clipboard = SystemClipboard()
            guard clipboard.access != .denied else { return clipboardRead(.none, id: id) }
            let box = WeakBox(self)
            Task { @MainActor in
                let content = await ClipboardReader.read(within: Self.clipboardReadLimit) { clipboard.content(imageData: id >= 0) }
                guard let self = box.value else { return }
                // Secure input on meanwhile (a password field focused): nothing.
                self.clipboardRead(self.services.secureInputActive() ? .none : content ?? .none, id: id)
            }
        }
    }

    /// The clipboard read for `id`, to the session.
    @MainActor
    private func clipboardRead(_ content: ClipboardContent, id: Int) {
        // Only how much: never the text or the image itself.
        log.notice("clipboard for \(id < 0 ? "clipboard history" : "a command", privacy: .public): \(Self.logged(content), privacy: .public)")
        received(.clipboard(content, id: id))
    }

    /// What the log says of the clipboard read: only how much, never the text or the image.
    static func logged(_ content: ClipboardContent) -> String {
        switch content {
        case let .text(text): return "\(text.count) chars"
        case let .image(image): return image.isEmpty ? "an image (its data not read)" : "an image of \(image.count / 1024) KB"
        case .none: return "nothing usable"
        }
    }

    /// Vision loaded ahead of time, in the languages a screenshot is read in (`ScreenText.languages`), once a command
    /// that takes one is picked (`Composer.draftTakesScreenshot`; not on "@" alone, a mention in a chat app) with an image
    /// on the clipboard (only the clipboard's types are looked at), once per clipboard: the screenshot pasted next is read
    /// quickly.
    @MainActor
    func warmUpScreenshotReading() {
        guard warmsUpVision, composer.draftTakesScreenshot, !services.secureInputActive() else { return }
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != Self.warmedFor else { return }
        Self.warmedFor = pasteboard.changeCount
        let types = pasteboard.types ?? []
        guard types.contains(.png) || types.contains(.tiff) else { return }
        let recognizer = services.recognizeText, languages = ScreenText.languages(services.loadSettings())
        Task.detached(priority: .utility) { await recognizer.prepare(languages: languages) }
    }

    /// The clipboard Vision was last warmed up for (`warmUpScreenshotReading`).
    nonisolated(unsafe) static var warmedFor = -1

    /// The text around the caret (`Composer.readFieldText`), without the draft: up to 1,500 characters before it and after
    /// it as the field tells them (IMK), past the selection or the marked text. None during secure input, nor where the
    /// field's text stays here (`FieldInfo.textStaysHere`): a terminal (its text isn't being edited), a password manager.
    @MainActor
    func readFieldText(from target: IMKTextInput?) -> FieldText? {
        guard !Self.fieldInfo(target).textStaysHere else { return nil }
        return readFieldText(from: target, before: ReplyContext.Limits.fieldBefore, after: ReplyContext.Limits.fieldAfter, purpose: "@reply")
    }

    /// The text around the caret, up to `before` characters before it and `after` after it, for `purpose` (the log's):
    /// `FieldTextReading`, with this Mac's secure input as the session's services tell it.
    @MainActor
    func readFieldText(from target: IMKTextInput?, before beforeLimit: Int, after afterLimit: Int, purpose: String) -> FieldText? {
        FieldTextReading.read(from: target, before: beforeLimit, after: afterLimit, purpose: purpose,
                              secureInputActive: services.secureInputActive, isTerminal: Self.isTerminal(app:))
    }
}

/// The custom commands a built-in took the name of (`Config.freeBuiltinNames`): renamed once when the input method starts,
/// the config written, and the next text field says so once (`SessionServices.takeRenameNotice`).
enum BuiltinRenames {
    static let key = "builtinRenamesToTell"

    /// Renames them in the config at `url` (if any are to be), writes only their names, and keeps their new names to tell. The new
    /// names are free of the plugins' and script extensions' too (`taken`; nil: the installed ones, looked for only when
    /// a custom command has a built-in's name).
    @discardableResult
    static func apply(configURL url: URL = Config.defaultURL, defaults: UserDefaults = .standard,
                      taken: [String]? = nil) -> [(old: String, new: String)] {
        guard var config = try? Config.load(from: url) else { return [] }
        let builtins = Set(Command.builtins.map(\.name))
        guard config.customCommands.contains(where: { builtins.contains($0.name.lowercased()) }) else { return [] }
        let others = taken ?? PluginStore.load().0.map(\.name) + LiveExtensions.load(config).commands.flatMap(\.names)
        let found = config.freeBuiltinNames(taken: others)
        guard !found.isEmpty else { return [] }
        // Only the names change in the file (`Config.writeRenames`): every other key stays as it was.
        let renamed: [(old: String, new: String)]
        do {
            renamed = try Config.writeRenames(found, at: url)
        } catch {
            log.error("could not rename custom commands for the built-in ones: \(String(describing: error), privacy: .public)")
            return []
        }
        guard !renamed.isEmpty else { return [] }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        log.notice("custom commands renamed for the built-in ones: \(renamed.count)")
        defaults.set((defaults.stringArray(forKey: key) ?? []) + renamed.map { $0.old + "\t" + $0.new }, forKey: key)
        return renamed
    }

    /// The notice for the names kept to tell, once: they're forgotten as it's taken. Nil: none.
    static func takeNotice(_ messages: Composer.ReplyMessages, defaults: UserDefaults = .standard) -> String? {
        guard let pairs = defaults.stringArray(forKey: key), !pairs.isEmpty else { return nil }
        defaults.removeObject(forKey: key)
        return pairs.map { pair in
            let parts = pair.split(separator: "\t", maxSplits: 1).map(String.init)
            let (old, new) = parts.count == 2 ? (parts[0], parts[1]) : ("reply", pair)
            return messages.renamed(old: old, new: new)
        }.joined(separator: "\n")
    }
}
