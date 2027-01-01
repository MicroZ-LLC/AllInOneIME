import Testing

@Suite(.serialized)
struct ReplacementUndoInAPageTests {
    @Test(arguments: ["selected", "within", "late", "marked"]) func typingOnAfterAnUndoKeepsWhatCameBack(_ way: String) throws {
        let report = try ControllerOffMainChild.run("replace-undo-\(way)")
        #expect(report["put"] == "Did you receive it?", "\(report)")
        #expect(report["typedOn"] == "Did you recieve it?x", "the next letter went over the text that came back: \(report)")
    }

    @Test(arguments: [("elsewhere", "Dixd you recieve it?"), ("whole-line", "x"), ("nothing", "Did you receive it?x")])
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
            field.takesCaretFromEmptyMark = true
            OffMain.controller.clientOverride = field
            OffMain.controller.activateServer(field)
            OffMain.pump(0.3)
            let row: [SessionOutput] = way == "marked" ? [.rowByKey] : []
            let check = ReplacementCheck(expected: "ieve it?", otherwise: "")
            OffMain.controller.apply(row + [.checkNextReplace(check), .replace("eive it?", range: 11..<19)], client: field)
            OffMain.pump(0.3)
            OffMain.say("put", field.text)
            field.selection = NSRange(location: 19, length: 0)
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
            OffMain.pump(0.7)
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
        }
    }
    """#
}
