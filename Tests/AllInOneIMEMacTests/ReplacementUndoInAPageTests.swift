import AllInOneIMEMac
import Testing

protocol TypingKeyMissing {}

extension TypingKeyMissing {
    func keyCode(typing _: String) -> UInt16? { nil }
}

extension KeyboardLayout: TypingKeyMissing {}

@Suite(.serialized)
struct ReplacementUndoInAPageTests {
    @Test(arguments: [
        ("told", "Did you recieve it?x"), ("untold", "Did you recieve it?x"), ("untold-electron", "Did you recieve it?x"),
        ("untold-oldcaret", "Did you recieve it?x"), ("untold-late-electron", "Did you recieve it?x"), ("untold-marked", "Did you recieve it?x"),
        ("untold-shown", "Did you recieve it?x"), ("untold-shown-tail", "Did you recieve it?x Thanks."), ("within-shown", "Did you recieve it?x"),
        ("within-shown-settling", "Did you recieve it?x"), ("within-shown-lagging-tail", "Did you recieve it?x Thanks."),
    ])
    func typingOnAfterAnUndoKeepsWhatCameBack(_ way: String, _ typedOn: String) throws {
        let report = try ControllerOffMainChild.run("replace-undo-\(way)")
        #expect(report["put"]?.hasPrefix("Did you receive it?") == true, "\(report)")
        #expect(report["typedOn"] == typedOn, "the next letter went over the text that came back: \(report)")
    }

    @Test(arguments: [
        ("elsewhere", "Dixd you recieve it?"), ("whole-line", "x"), ("untold-refused-tail", "Did you receive it?x Thanks."),
        ("untold-tail", "Did you recx Thanks."), ("untold-key", "Did you recx"), ("untold-control", "Did you recx"),
        ("untold-clicked", "Did you recievxe it?"), ("within", "Did you recievxe it?"), ("untold-nopage", "Did you recx"),
        ("untold-left", "Did you recx"),
    ])
    func anotherCaretIsLeftAlone(_ way: String, _ typedOn: String) throws {
        let report = try ControllerOffMainChild.run("replace-undo-\(way)")
        #expect(report["typedOn"] == typedOn && report["presses"] == "0", "\(report)")
    }

    @Test(arguments: [("US", 0x03), ("French", 0x03), ("Dvorak", 0x10)] as [(String, UInt16)])
    func theKeyPressedTypesAnFInTheKeyboardLayout(_ layout: String, _ key: UInt16) throws {
        let layout = try #require(KeyboardLayout(id: "com.apple.keylayout.\(layout)"))
        #expect(layout.keyCode(typing: "f") == key)
    }
}

enum ReplacementUndoHarness {
    static let swift = #"""

    extension ReplaceRound {
        static func undo(_ way: String) {
            let asked = Set(way.split(separator: "-").map(String.init))
            let tail = asked.contains("tail") ? " Thanks." : "", slip = "Did you recieve it?" + tail
            let field = SelectingField(app: "com.google.Chrome", text: slip, selection: NSRange(location: 19, length: 0))
            nonisolated(unsafe) let page = field
            var presses = 0
            OffMain.controller.chromiumApp = { _ in !asked.contains("nopage") }
            OffMain.controller.electronApp = { _ in asked.contains("electron") }
            tellCaret(of: field)
            tellSelection(of: field)
            if !asked.contains("shown") { ResultCaret.access.focused = { _, _ in nil } }
            let isLagging = asked.contains("lagging"), caretReads = OSAllocatedUnfairLock(initialState: 0), shownCaret = LinesCaret.access.caret
            LinesCaret.access.caret = { field in
                let reads = caretReads.withLock { $0 += 1; return $0 }
                return isLagging && reads <= 2 ? 19 : shownCaret(field)
            }
            AllInOneIMEInputController.pressForward = { _ in
                presses += 1
                DispatchQueue.main.async {
                    page.toldBeforeAnUndo = nil
                    let end = page.selection.length > 0 ? NSMaxRange(page.selection) : min(page.selection.location + 1, page.length16)
                    page.selection = NSRange(location: end, length: 0)
                }
            }
            var click: (@MainActor () -> Void)?
            AllInOneIMEInputController.watchClicks = { clicked in
                click = clicked
                return {}
            }
            OffMain.controller.clientOverride = field
            OffMain.controller.keysReachField = { _ in !asked.contains("left") }
            OffMain.controller.activateServer(field)
            OffMain.pump(0.3)
            let row: [SessionOutput] = asked.contains("marked") ? [.rowByKey] : []
            let check = ReplacementCheck(expected: "ieve it?", otherwise: "")
            OffMain.controller.apply(row + [.checkNextReplace(check), .replace("eive it?", range: 11..<19)], client: field)
            OffMain.pump(0.3)
            OffMain.say("put", field.text)
            field.selection = NSRange(location: 19, length: 0)
            if asked.contains("key") { press("\u{F703}", "\u{F703}", 124, .numericPad, field) }
            let told = asked.contains("oldcaret") ? slip : field.text
            press("z", "z", 6, asked.contains("control") ? .control : .command, field)
            if asked.contains("untold") { field.toldBeforeAnUndo = (told, field.selection) }
            if asked.contains("late") { OffMain.pump(0.05) }
            takeBack(asked, slip: slip, in: field)
            if asked.contains("clicked") { click?() }
            if asked.contains("settling") {
                field.selection = NSRange(location: 11, length: 0)
                OffMain.pump(0.015)
                field.selection = NSRange(location: 14, length: 0)
            }
            OffMain.pump(0.8)
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
            OffMain.say("presses", presses)
        }

        static func takeBack(_ asked: Set<String>, slip: String, in field: SelectingField) {
            guard !asked.contains("refused") else { return }
            field.text = asked.contains("whole") ? "" : slip
            switch true {
            case asked.contains("within"), asked.contains("clicked"): field.selection = NSRange(location: 14, length: 0)
            case asked.contains("elsewhere"): field.selection = NSRange(location: 2, length: 0)
            case asked.contains("whole"): field.selection = NSRange(location: 0, length: 0)
            default: field.selection = NSRange(location: 11, length: 8)
            }
        }
    }
    """#
}
