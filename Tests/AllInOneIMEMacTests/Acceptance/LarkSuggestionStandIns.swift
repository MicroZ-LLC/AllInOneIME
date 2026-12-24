enum LarkSuggestionStandIns {
    static let program = ##"""
    import AllInOneIMECore
    import AppKit

    struct Watcher {
        let token = NSObject()
        let events: NSEvent.EventTypeMask
        var elsewhere: ((NSEvent) -> Void)?
        var own: ((NSEvent) -> NSEvent?)?
    }

    enum Mouse {
        nonisolated(unsafe) static var watchers: [Watcher] = []
        nonisolated(unsafe) static var wheelAt = -TimeInterval.infinity
        nonisolated(unsafe) static var buttonAt = -TimeInterval.infinity

        static var watching: [Watcher] { watchers.filter { $0.events.contains(.scrollWheel) && !$0.events.contains(.leftMouseUp) } }

        static func standIn() {
            let elsewhere: @convention(block) (AnyObject, UInt64, @escaping @convention(block) (NSEvent) -> Void) -> AnyObject? = { _, events, told in
                watchers.append(Watcher(events: NSEvent.EventTypeMask(rawValue: events), elsewhere: told))
                return watchers.last?.token
            }
            let own: @convention(block) (AnyObject, UInt64, @escaping @convention(block) (NSEvent) -> NSEvent?) -> AnyObject? = { _, events, told in
                watchers.append(Watcher(events: NSEvent.EventTypeMask(rawValue: events), own: told))
                return watchers.last?.token
            }
            let removed: @convention(block) (AnyObject, AnyObject) -> Void = { _, token in watchers.removeAll { $0.token === token } }
            let others = #selector(NSEvent.addGlobalMonitorForEvents(matching:handler:)), ours = #selector(NSEvent.addLocalMonitorForEvents(matching:handler:))
            replace(class_getClassMethod(NSEvent.self, others), "watch of the other apps' events", with: elsewhere)
            replace(class_getClassMethod(NSEvent.self, ours), "watch of the own events", with: own)
            replace(class_getClassMethod(NSEvent.self, #selector(NSEvent.removeMonitor(_:))), "end of a watch", with: removed)
        }

        @MainActor
        static func use(_ pointer: LarkSuggestion.Pointer, onThePanel: Bool) {
            let panel = CandidatePanel.shared, event = event(of: pointer, in: panel)
            if pointer == .wheel { wheelAt = Times.session } else { buttonAt = Times.session }
            Times.session += 0.01
            let telling = watchers.filter { $0.events.contains(NSEvent.EventTypeMask(type: event.type)) }
            guard onThePanel else {
                return telling.forEach { told in if watchers.contains(where: { $0.token === told.token }) { told.elsewhere?(event) } }
            }
            guard let event = telling.compactMap(\.own).reduce(event as NSEvent?, { given, told in given.flatMap(told) }) else { return }
            switch pointer {
            case .wheel: panel.view.scrollWheel(with: event)
            case .left: panel.view.mouseDown(with: event)
            case .right: panel.view.rightMouseDown(with: event)
            case .other: panel.view.otherMouseDown(with: event)
            }
        }

        @MainActor
        private static func event(of pointer: LarkSuggestion.Pointer, in panel: CandidatePanel) -> NSEvent {
            let row = panel.view.rowFrame(0) ?? .zero, place = panel.view.convert(NSPoint(x: row.midX, y: row.midY), to: nil)
            let made: NSEvent? = switch pointer {
            case .wheel: CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -1, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:))
            case .other:
                CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: .zero, mouseButton: .center).flatMap(NSEvent.init(cgEvent:))
            case .left, .right: NSEvent.mouseEvent(
                with: pointer == .left ? .leftMouseDown : .rightMouseDown, location: place, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            }
            guard let made else { fail("no event of \(pointer.rawValue)") }
            return made
        }
    }

    enum KnownField {
        @MainActor
        static func standIn(in controller: AllInOneIMEInputController) {
            let keeper = DraftKeeper.shared
            keeper.readers.identity = { FieldIdentity(element: "the field typed in" as CFString) }
            (keeper.readers.sourceIsOurs, keeper.readers.frontmostProcess) = ({ true }, { nil })
            (keeper.readers.distributed, keeper.settle) = (NotificationCenter(), 0.01)
            AllInOneIMEInputController.anchorReaders.listedWindow = { _ in nil }
            AllInOneIMEInputController.anchorReaders.process = { _ in nil }
            controller.clientOverride = nil
        }
    }

    enum MacOSKeys {
        @MainActor
        static func press(_ key: LarkSuggestion.Press, in controller: AllInOneIMEInputController) -> Bool {
            let held = [(VirtualKey.leftShift, CGEventFlags.maskShift), (UInt16(55), .maskCommand)].filter { key.flags & UInt($0.1.rawValue) != 0 }
            var flags: CGEventFlags = []
            for (code, flag) in held {
                flags.insert(flag)
                _ = controller.keyAtTap(event(code, flags, .flagsChanged))
            }
            let down = event(key.code, flags, .keyDown), characters = Array(key.characters.utf16)
            down.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
            let taken = controller.keyAtTap(down) == true
            for (code, flag) in held.reversed() {
                flags.remove(flag)
                _ = controller.keyAtTap(event(code, flags, .flagsChanged))
            }
            return taken
        }

        private static func event(_ code: UInt16, _ flags: CGEventFlags, _ type: CGEventType) -> CGEvent {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { fail("no key \(code) for the key tap") }
            (event.type, event.flags) = (type, flags)
            event.timestamp = CGEventTimestamp(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
            return event
        }
    }

    final class Zhuyin: PinyinEngine {
        private var typed = "", latin = false

        func processKey(_ key: Int32, mask: Int32) -> Bool {
            let sounds: [Int32: String] = [0x33: "ˇ", 0x34: "ˋ", 0x35: "ㄓ", 0x36: "ˊ", 0x37: "˙"]
            if key == RimeKey.escape, !typed.isEmpty {
                typed = ""
                return true
            }
            guard !latin, mask == 0, let sound = sounds[key] else { return false }
            typed += sound
            return true
        }

        func takeCommit() -> String? { nil }
        func snapshot() -> EngineSnapshot {
            let found = typed == "ㄓ" ? [EngineCandidate(label: "1", text: "之"), EngineCandidate(label: "2", text: "知")] : []
            return EngineSnapshot(isComposing: !typed.isEmpty, preedit: typed, cursor: typed.count, candidates: found, isAsciiMode: latin)
        }

        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? {
            defer { typed = "" }
            return typed.isEmpty ? nil : typed
        }
        var rawInput: String { typed }
        func clearComposition() { typed = "" }
        func setAsciiMode(_ on: Bool) { latin = on }
        func selectSchema(_ id: String) -> Bool { true }
    }

    extension LarkSuggestion.Second {
        private static let hangul = #"""
        {"keys": {"15": "ㄱ", "40": "ㅏ"}, "shiftKeys": {}, "initials": "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ", "medials": "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ",
        "finals": "ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ", "compoundVowels": {}, "compoundFinals": {}}
        """#

        func standsIn(for settings: inout Config, _ services: inout SessionServices) {
            switch self {
            case .french: settings.setOrder([Language.english, .french])
            case .zhuyin, .zhuyinFirst:
                let engine = Zhuyin()
                settings.setOrder(self == .zhuyin ? [Language.english, .chinese] : [Language.chinese, .english])
                settings.pinyinScheme = PinyinScheme.zhuyin.rawValue
                (services.levelOne, services.engineIsValid, services.englishDictionary) = ({ .engine(engine) }, { $0 === engine }, { nil })
                services.usableLanguages = { $0 }
            case .korean:
                guard let tables = try? JSONDecoder().decode(HangulTables.self, from: Data(Self.hangul.utf8)) else { fail("no Korean keys") }
                settings.setOrder([Language.english, .korean])
                (services.usableLanguages, services.hangulTables) = ({ $0 }, { tables })
            case .code:
                let python = CodingLanguagePack(language: "python", title: "Python", version: "1", keywords: ["import"], snippets: [])
                settings.setOrder([Language.english])
                settings.codingLanguage = python.language
                services.suggestions.codingPacks = { [python] }
            }
        }
    }
    """##
}
