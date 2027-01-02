import Testing

@Suite
struct PlacingTextTests {
    @Test(arguments: RecordedPlacing.apps)
    func everyWayOfPuttingTextInReachesTheFieldAsItDid(_ app: String) throws {
        let report = try ControllerOffMainChild.run("place-\(app)")
        let recorded = RecordedPlacing.recorded(for: app)
        #expect(report.count > 40, "\(report.count) ways tried")
        #expect(Set(recorded.keys).subtracting(report.keys).isEmpty, "ways no longer tried")
        for (way, told) in report.sorted(by: { $0.key < $1.key }) {
            let now = RecordedPlacing.Trace(told)
            guard let before = recorded[way] else {
                Issue.record("not recorded: \(app) \(way) \(told)")
                continue
            }
            #expect(now.steps == before.steps, "\(app), \(way)")
            #expect(now.asks <= before.asks, "\(app), \(way): the field is asked more often while the key waits")
        }
    }
}

enum PlacingTextHarness {
    static let swift = #"""
    import AllInOneIMECore
    import AppKit
    import InputMethodKit

    final class PlacedField: SelectingField {
        var steps: [String] = []
        var asks = 0

        static func shown(_ string: Any?) -> String {
            let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            return "\"" + text.replacingOccurrences(of: "\n", with: "|") + "\""
        }
        private static func shown(_ range: NSRange) -> String {
            range.location == NSNotFound ? "" : " at \(range.location)+\(range.length)"
        }
        override func insertText(_ string: Any!, replacementRange: NSRange) {
            steps.append("insert " + Self.shown(string) + Self.shown(replacementRange))
            super.insertText(string, replacementRange: replacementRange)
        }
        override func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
            steps.append("mark " + Self.shown(string) + Self.shown(replacementRange))
            super.setMarkedText(string, selectionRange: selectionRange, replacementRange: replacementRange)
        }
        override func selectedRange() -> NSRange {
            asks += 1
            return super.selectedRange()
        }
        override func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            asks += 1
            return super.attributedSubstring(from: range)
        }
        var ending: String {
            let whole = text as NSString
            let shown = whole.substring(to: selection.location) + "‹" + whole.substring(with: selection) + "›" + whole.substring(from: NSMaxRange(selection))
            return Self.shown(shown) + (marked == nil ? "" : " still marked")
        }
    }

    @MainActor
    enum PlacingRound {
        static let native = ["com.apple.TextEdit", "com.apple.dt.Xcode", "com.apple.Terminal"]
        static let electron = ["com.tinyspeck.slackmacgap", "com.microsoft.VSCode", "co.zeit.hyper"]
        static let texts = [("letter", "x"), ("words", "two words"), ("lines", "one\ntwo")]
        static let selected = 3..<16
        static var app = ""
        static var field: PlacedField!
        static var controller: AllInOneIMEInputController { OffMain.controller }

        static var tellsNoField: Bool { app == "com.tencent.xinWeChat" }

        enum Start { case caret, empty, selection, command, untold, history, token }

        static func run(_ way: String) {
            app = String(way.dropFirst("place-".count))
            SecureInput.probe = { nil }
            for (name, text) in texts {
                for (when, key) in [("", [SessionOutput]()), ("key-", [.rowByKey])] {
                    put("\(when)caret-\(name)", .caret, key + [.commit(text)])
                    put("\(when)selection-\(name)", .selection, key + [.replace(text, range: selected)])
                    put("\(when)command-\(name)", .command, key + [.replace(text, range: selected)])
                    put("\(when)untold-\(name)", .untold, key + [.commit(text)])
                    put("\(when)history-\(name)", .history, key + [.commit(text)])
                    put("\(when)token-\(name)", .token, key + [.checkNextReplace(.init(expected: "@a", otherwise: "")), .replace(text, range: 3..<5)])
                }
                put("tap-caret-\(name)", .caret, [.rowByKey, .commit(text)], atTap: true)
                put("tap-command-\(name)", .command, [.rowByKey, .replace(text, range: selected)], atTap: true)
                put("noreach-command-\(name)", .command, [.replace(text, range: selected)], keysReach: false)
                put("noreach-untold-\(name)", .untold, [.commit(text)], keysReach: false)
                put("typed-caret-\(name)", .caret, [.typeOut(text)])
                put("typed-untold-\(name)", .untold, [.typeOut(text)])
                put("afterkey-caret-\(name)", .caret, [.commitAfterKey(text)])
                put("key-othertoken-\(name)", .token, [.rowByKey, .checkNextReplace(.init(expected: "@b", otherwise: text)), .replace(text, range: 3..<5)])
            }
            for start in [Start.selection, .command] {
                put("typed-\(start)", start, [.replace("", range: selected), .typeOut("two words")])
                put("key-typed-\(start)", start, [.rowByKey, .replace("", range: selected), .typeOut("two words")])
            }
            for (name, start) in [("caret", Start.caret), ("empty", .empty), ("selection", .selection)] {
                put("key-nothing-\(name)", start, [.rowByKey])
                put("key-rows-\(name)", start, [.rowsTookKey])
            }
            put("caretmark", .caret, [.commit("()"), .moveCaret(back: 1, after: "()")])
            put("key-caretmark", .caret, [.rowByKey, .commit("()"), .moveCaret(back: 1, after: "()")])
            put("key-twice", .caret, [.rowByKey, .commit("x")], then: { controller.apply([.rowByKey, .commit("two words")], client: field) })
            put("key-left", .caret, [.rowByKey, .commit("x")], then: { controller.deactivateServer(field) })
        }

        static func put(_ way: String, _ start: Start, _ outputs: [SessionOutput], atTap: Bool = false, keysReach: Bool = true,
                        then: () -> Void = {}) {
            let tries = tellsNoField || native.contains(app) || app.contains("hyper") ? 1 : 4
            guard (0..<tries).contains(where: { _ in prepare(start, keysReach: keysReach) }) else { return OffMain.say(way, "0 the command is written in the field") }
            (field.steps, field.asks) = ([], 0)
            controller.atTap = atTap
            controller.apply(outputs, client: field)
            then()
            let asks = field.asks
            controller.atTap = false
            field.steps.append("/")
            settle()
            OffMain.say(way, "\(asks) \(field.steps.joined(separator: ", ")) \(field.ending)")
            controller.deactivateServer(field)
        }

        static func settle() {
            OffMain.pump(3) { controller.pendingReplace == nil && !controller.isTypingOut && !controller.hasMarkedText }
            let mayBeFollowed = !native.contains(app) && field.steps.contains { $0.contains("|") || $0.contains(" at ") }
            if mayBeFollowed { OffMain.pump(0.65) { field.steps.contains { $0.hasPrefix("caret to") } } }
            OffMain.pump(0.05)
        }

        static func prepare(_ start: Start, keysReach: Bool) -> Bool {
            OffMain.make()
            let controller = controller
            controller.chromiumApp = { app in app.map { !native.contains($0) } ?? false }
            controller.electronApp = { app in app.map(electron.contains) ?? false }
            controller.selectionByAccessibility = false
            controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 1_000_000) }
            controller.typeOutRandom = { 0.99 }
            controller.canPasteInTerminal = { true }
            field = made(start)
            follow(field)
            controller.pasteInTerminal = { [field] text in
                try? await Task.sleep(nanoseconds: 5_000_000)
                field?.steps.append("paste " + PlacedField.shown(text))
                return true
            }
            controller.selectBackwards = { [field] count in later(field!, "⇧←×\(count)") { NSRange(location: $0.location - count, length: count) } }
            controller.keysReachField = { _ in keysReach }
            AllInOneIMEInputController.isInPageTerminal = { _ in false }
            AllInOneIMEInputController.watchClicks = { _ in {} }
            AllInOneIMEInputController.pressRight = { [field] in later(field!, "→") { NSRange(location: NSMaxRange($0), length: 0) } }
            switch start {
            case .command, .untold:
                enter()
                ReplaceRound.press("@", "@", 19, .shift, field)
                OffMain.pump(0.1)
                guard field.text == "ok woxiangchifan then" else { return false }
                if start == .untold { field.selection = NSRange(location: 3, length: 13) }
            case .history: controller.placing.pastedOver = (NSRange(location: 3, length: 13), "woxiangchifan", controller.fieldSession)
            default: break
            }
            return true
        }

        static func enter() {
            let isSecure: Bool? = tellsNoField ? nil : false
            AllInOneIMEInputController.focusedFieldReaders.isSecure = { _ in isSecure }
            if tellsNoField { controller.passwordField = nil } else { controller.passwordField = { false } }
            controller.clientOverride = field
            controller.activateServer(field)
            OffMain.pump(0.3)
            controller.composer.setInputMode(.english)
        }

        static func later(_ field: PlacedField, _ key: String, _ moved: @escaping (NSRange) -> NSRange) {
            field.steps.append(key)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { field.selection = moved(field.selection) }
        }

        static func made(_ start: Start) -> PlacedField {
            switch start {
            case .empty: return PlacedField(app: app, text: "", selection: NSRange(location: 0, length: 0))
            case .caret: return PlacedField(app: app, text: "ok ", selection: NSRange(location: 3, length: 0))
            case .token: return PlacedField(app: app, text: "ok @a", selection: NSRange(location: 5, length: 0))
            case .history: return PlacedField(app: app, text: "ok woxiangchifan then", selection: NSRange(location: 16, length: 0))
            case .selection, .command, .untold:
                let field = PlacedField(app: app, text: "ok woxiangchifan then", selection: NSRange(location: 3, length: 13))
                field.tellsItsText = start != .untold
                return field
            }
        }

        static func follow(_ field: PlacedField) {
            nonisolated(unsafe) let field = field
            ReplaceRound.tellCaret(of: field)
            ReplaceRound.tellSelection(of: field)
            let (moveLines, moveResult) = (LinesCaret.access.moveCaret, ResultCaret.access.moveCaret)
            LinesCaret.access.moveCaret = { place, offset in
                DispatchQueue.main.sync { field.steps.append("caret to \(offset)") }
                moveLines(place, offset)
            }
            ResultCaret.access.moveCaret = { place, offset in
                DispatchQueue.main.sync { field.steps.append("caret to \(offset)") }
                moveResult(place, offset)
            }
        }
    }
    """#
}
