import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    static func clipboardContent(_ pasteboard: NSPasteboard, imageData: Bool = true) -> ClipboardContent {
        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny { return .none }
        return SystemClipboard(name: pasteboard.name).content(imageData: imageData)
    }

    static let clipboardReadLimit: TimeInterval = 30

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
                self.clipboardRead(self.services.secureInputActive() ? .none : content ?? .none, id: id)
            }
        }
    }

    @MainActor
    private func clipboardRead(_ content: ClipboardContent, id: Int) {
        log.notice(
            "clipboard for \(id < 0 ? "clipboard history" : "a command", privacy: .public): \(Self.logged(content), privacy: .public)")
        received(.clipboard(content, id: id))
    }

    static func logged(_ content: ClipboardContent) -> String {
        switch content {
        case let .text(text): return "\(text.count) chars"
        case let .image(image): return image.isEmpty ? "an image (its data not read)" : "an image of \(image.count / 1024) KB"
        case .none: return "nothing usable"
        }
    }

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

    nonisolated(unsafe) static var warmedFor = -1

    @MainActor
    func readFieldText(from target: IMKTextInput?) -> FieldText? {
        guard !Self.fieldInfo(target).textStaysHere else { return nil }
        return readFieldText(
            from: target, before: ReplyContext.Limits.fieldBefore, after: ReplyContext.Limits.fieldAfter, purpose: "@reply")
    }

    @MainActor
    func readFieldText(from target: IMKTextInput?, before beforeLimit: Int, after afterLimit: Int, purpose: String) -> FieldText? {
        FieldTextReading.read(
            from: target, before: beforeLimit, after: afterLimit, purpose: purpose,
            secureInputActive: services.secureInputActive, isTerminal: Self.isTerminal(app:))
    }
}

enum CommandNames {
    private static let addonsKeptKey = "usedAddonsKept"

    static func settle() {
        keepUsedAddons()
        BuiltinRenames.apply()
    }

    static func keepUsedAddons(configURL: URL = Config.defaultURL, defaults: UserDefaults = .standard, usage: CommandUsage? = nil) {
        guard !defaults.bool(forKey: addonsKeptKey) else { return }
        let kept = SettingsStore(configURL: configURL).keepUsedAddons(usage ?? CommandUsageStore.usage)
        if kept { defaults.set(true, forKey: addonsKeptKey) } else { log.error("could not keep the add-on commands used before") }
    }
}

enum BuiltinRenames {
    static let key = "builtinRenamesToTell"

    @discardableResult
    static func apply(
        configURL url: URL = Config.defaultURL, defaults: UserDefaults = .standard,
        taken: [String]? = nil
    ) -> [(old: String, new: String)] {
        guard var config = try? Config.load(from: url) else { return [] }
        guard config.customCommands.contains(where: { config.isBuiltinName($0.name) }) else { return [] }
        let others = taken ?? PluginStore.load().0.map(\.name) + LiveExtensions.load(config).commands.flatMap(\.names)
        let found = config.freeBuiltinNames(taken: others)
        guard !found.isEmpty else { return [] }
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
