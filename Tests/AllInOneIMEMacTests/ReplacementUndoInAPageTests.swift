import Testing

@Suite(.serialized)
struct ReplacementUndoInAPageTests {
    @Test(arguments: ["untold", "told", "within", "late", "marked", "electron"]) func typingOnAfterAnUndoKeepsWhatCameBack(_ way: String) throws {
        let report = try ControllerOffMainChild.run("replace-undo-\(way)")
        #expect(report["put"] == "Did you receive it?", "\(report)")
        #expect(report["typedOn"] == "Did you recieve it?x", "the next letter went over the text that came back: \(report)")
    }

    @Test(arguments: [("elsewhere", "Dixd you recieve it?"), ("whole-line", "x"), ("nothing", "Did you receive it?x"),
                      ("key-between", "Did you recx"), ("clicked", "Did you recievxe it?"), ("moved-later", "Did you recievxe it?"), ("no-page", "Did you recx")])
    func anotherCaretIsLeftAlone(_ way: String, _ typedOn: String) throws {
        let report = try ControllerOffMainChild.run("replace-undo-\(way)")
        #expect(report["typedOn"] == typedOn, "\(report)")
    }
}

enum ReplacementUndoHarness {
    static let swift = #"""

    extension ReplaceRound {
        static func undo(_ way: String) {
            let (slip, fixed) = ("Did you recieve it?", "Did you receive it?")
            let field = SelectingField(app: "com.google.Chrome", text: slip, selection: NSRange(location: 19, length: 0))
            if way == "no-page" { OffMain.controller.chromiumApp = { _ in false } }
            OffMain.controller.electronApp = { _ in way == "late" || way == "electron" }
            tellCaret(of: field)
            nonisolated(unsafe) let page = field
            AllInOneIMEInputController.pressRight = {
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
            OffMain.controller.activateServer(field)
            OffMain.pump(0.3)
            let row: [SessionOutput] = way == "marked" ? [.rowByKey] : []
            let check = ReplacementCheck(expected: "ieve it?", otherwise: "")
            OffMain.controller.apply(row + [.checkNextReplace(check), .replace("eive it?", range: 11..<19)], client: field)
            OffMain.pump(0.3)
            OffMain.say("put", field.text)
            field.selection = NSRange(location: 19, length: 0)
            if way == "key-between" { press("\u{F703}", "\u{F703}", 124, .numericPad, field) }
            if ["untold", "marked", "electron"].contains(way) { field.toldBeforeAnUndo = (field.text, field.selection) }
            press("z", "z", 6, .command, field)
            if way == "late" { OffMain.pump(0.05) }
            if way != "nothing" { field.text = way == "whole-line" ? "" : slip }
            switch way {
            case "within": field.selection = NSRange(location: 14, length: 0)
            case "elsewhere": field.selection = NSRange(location: 2, length: 0)
            case "whole-line": field.selection = NSRange(location: 0, length: 0)
            case "nothing": break
            default: field.selection = NSRange(location: 11, length: 8)
            }
            if way == "clicked" { click?() }
            if way == "moved-later" { OffMain.pump(0.15) }
            if way == "clicked" || way == "moved-later" { field.selection = NSRange(location: 14, length: 0) }
            OffMain.pump(0.7)
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
        }
    }
    """#
}
