import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct SelectionReplacedInAPageTests {
    static let apps = ["com.google.Chrome", "com.tinyspeck.slackmacgap", "com.apple.TextEdit"]

    @Test(arguments: apps)
    func theCaretComesAfterTheResultAndTypingGoesOnThere(_ app: String) throws {
        let report = try ControllerOffMainChild.run("replace-\(app)")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
        #expect(report["selected"] == "", "the result is still selected: \(report)")
        #expect(report["typedOn"] == "ok 我想吃饭x then", "the next letter went in place of the result: \(report)")
    }

    @Test(arguments: apps)
    func theCaretComesAfterAResultLongerThanTheSelection(_ app: String) throws {
        let report = try ControllerOffMainChild.run("replace-longer-\(app)")
        #expect(report["replaced"] == "ok a much longer answer than that then", "\(report)")
        #expect(report["typedOn"] == "ok a much longer answer than thatx then", "the next letter went into the result: \(report)")
    }

    @Test func aSelectionMadeRightAfterTheResultIsKept() throws {
        let report = try ControllerOffMainChild.run("replace-elsewhere")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
        #expect(report["selected"] == "我想", "the new selection is gone: \(report)")
    }

    @Test(arguments: ["left", "left-at-once"]) func theSameTextSelectedInAnotherFieldIsLeftAlone(_ when: String) throws {
        let report = try ControllerOffMainChild.run("replace-\(when)")
        #expect(report["selected"] == "我想吃饭", "the caret moved in a field the result didn't go into: \(report)")
    }

    @Test(arguments: ["com.microsoft.VSCode", "com.google.Chrome"])
    func theMagicKeyKeepsASelectionTheFieldDoesNotTell(_ app: String) throws {
        let report = try ControllerOffMainChild.run("replace-untold-\(app)")
        #expect(report["composing"] == "true", "the magic key opened no commands: \(report)")
        #expect(report["text"] == "ok woxiangchifan then", "the selected text is gone: \(report)")
    }

    @Test func aCodeEditorKeepsTheResult() throws {
        let report = try ControllerOffMainChild.run("replace-com.microsoft.VSCode")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
    }

    @Test(arguments: ["replace-longer-com.microsoft.VSCode", "replace-bykey-com.microsoft.VSCode"])
    func aCodeEditorTakesTheWholeResultBackInOneUndo(_ way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["replaced"] == "ok a much longer answer than that then", "\(report)")
        #expect(report["undoSteps"] == "1", "undone word by word: \(report)")
    }

    @Test func aCodeEditorThatWasStartingTellsItsSelectionLater() throws {
        let report = try ControllerOffMainChild.run("replace-starting")
        #expect(report["early"] == "none", "the app told its field too early for this test: \(report)")
        #expect(report["later"] == "woxiangchifan", "the selection is still not known: \(report)")
        #expect(report["asked"] == "3", "asked again after an answer, or not at all: \(report)")
    }

    @Test(arguments: ["", "ok ", "top\n\nok ", "\n\n", "top\n\n\n"])
    func theCaretComesAfterARowOfHistoryWithLineBreaks(_ before: String) throws {
        let report = try ControllerOffMainChild.run("replace-history-\(before)")
        #expect(report["shown"] == "true", "clipboard history didn't open: \(report)")
        #expect(report["typedOn"] == before.replacingOccurrences(of: "\n", with: "|") + "alpha one|beta two|gamma threex", "\(report)")
    }

    @Test(arguments: apps, ["key", "click"])
    func aResultWithLineBreaksGoesInAsItIsAndTheCaretComesAfterIt(_ app: String, _ by: String) throws {
        let report = try ControllerOffMainChild.run("replace-lines-\(by)-\(app)")
        #expect(report["typedOn"] == "ok if a {|    b||}x", "\(report)")
    }

    @Test func aCodeEditorTakesOneLineBackInOneUndo() throws {
        let report = try ControllerOffMainChild.run("replace-line")
        #expect(report["text"] == "ok three more words", "\(report)")
        #expect(report["undoSteps"] == "1", "undone word by word: \(report)")
    }

    @Test(arguments: [("empty", "one|twox"), ("blankfirst", "|abc|dex"), ("blankbelow", "top||abcx"), ("shortlines", "aa||ax"), ("shortest", "ok |ax"),
                      ("settling", "one|twox")])
    func theCaretComesAfterLines(_ way: String, _ typedOn: String) throws {
        let report = try ControllerOffMainChild.run("replace-\(way)")
        #expect(report["typedOn"] == typedOn, "\(report)")
    }

    @Test func textWithLineBreaksIsNeverOneChangeInAnAppWithATerminal() throws {
        let report = try ControllerOffMainChild.run("replace-lines-key-com.microsoft.VSCode")
        #expect(report["linesCommittedOverAMark"] == "false", "VS Code's terminal runs the first line by itself: \(report)")
    }

    @Test(arguments: [("terminal", "false"), ("editor", "true")], ["", "-bykey"])
    func linesInPlaceOfASelectionAreOneChangeOnlyInAnEditor(_ field: (name: String, oneChange: String), _ way: String) throws {
        let report = try ControllerOffMainChild.run("replace-\(field.name)\(way)")
        #expect(report["linesCommittedOverAMark"] == field.oneChange, "VS Code's terminal runs the first line by itself: \(report)")
        #expect(report["text"]?.contains("one") == true, "\(report)")
    }

    @Test func aLongTextIsReadInAFewCallsNotOnePerLine() throws {
        let report = try ControllerOffMainChild.run("replace-manylines")
        #expect(report["typedOn"]?.hasSuffix("|line 60x") == true, "\(report)")
        #expect(try #require(Int(report["reads"] ?? "")) < 60, "each call waits for the app on the main thread: \(report)")
    }

    @Test(arguments: [("row", "ok woxiangchifantwo wordsx then"), ("character", "ok woxiangchifan?x then"), ("typed", "ok woxiangchifantwo wordsx then"),
                      ("caret", "ok woxiangchifan()x then")])
    func whatIsPutInKeepsASelectionACodeEditorDoesNotTell(_ way: String, _ typedOn: String) throws {
        let report = try ControllerOffMainChild.run("replace-put-\(way)")
        #expect(report["composing"] == "true", "\(report)")
        #expect(report["typedOn"] == typedOn, "the selected text is gone: \(report)")
    }

    @Test(arguments: [("stays", "1", "true"), ("clicked", "1", "true"), ("appleft", "1", "true"), ("fieldleft", "1", "false")])
    func nothingIsPutInOverASelectionThatStaysOrInAnotherPlace(_ way: String, _ presses: String, _ isTold: String) throws {
        let report = try ControllerOffMainChild.run("replace-put-\(way)")
        #expect(report["text"] == "ok woxiangchifan then", "\(report)")
        #expect(report["presses"] == presses, "\(report)")
        #expect(report["told"] == isTold, "\(report)")
    }

    @Test(arguments: ["gone", "terminal"])
    func rightIsNotPressedWithoutASelectionOrInATerminal(_ way: String) throws {
        let report = try ControllerOffMainChild.run("replace-put-\(way)")
        #expect(report["presses"] == "0", "\(report)")
        #expect(report["text"]?.contains("two words") == true, "\(report)")
    }

    @Test func aSnippetsCaretMarkIsLeftToItsOwnMove() throws {
        let report = try ControllerOffMainChild.run("replace-caretmark")
        #expect(report["moved"] == "false", "\(report)")
        #expect(report["typedOn"] == "ok onex|two", "\(report)")
    }

    @Test func aKeyPressedFirstKeepsTheCaretWhereItIs() throws {
        let report = try ControllerOffMainChild.run("replace-pressed")
        #expect(report["moved"] == "false", "the caret jumped while typing went on: \(report)")
    }

    @Test func aKeyTheSystemHasNotCountedYetKeepsTheCaretToo() throws {
        let report = try ControllerOffMainChild.run("replace-typedearly")
        #expect(report["moved"] == "false", "the caret jumped while typing went on: \(report)")
    }

    @Test func theKeyThatPutsTheTextInIsNoTypingAfterIt() throws {
        let report = try ControllerOffMainChild.run("replace-accepted")
        #expect(report["moved"] == "true", "\(report)")
        #expect(report["typedOn"] == "ok if a {|    b||}x", "\(report)")
    }

    @Test func aSelectionThatMovedMeanwhileIsStillReplacedWhereItWas() throws {
        let report = try ControllerOffMainChild.run("replace-moved")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
    }
}

enum SelectionReplacedHarness {
    static let withoutResultCaret = #"""

    struct ResultCaretAccess {
        struct Selected {
            let text: String
            let end: Int
        }
        var focused: @Sendable (String, Bool) -> FieldIdentity? = { _, _ in nil }
        var selected: @Sendable (FieldIdentity) -> Selected? = { _ in nil }
        var moveCaret: @Sendable (FieldIdentity, Int) -> Void = { _, _ in }
        var wasPressed: @Sendable (TimeInterval) -> Bool = { _ in false }
    }

    enum ResultCaret {
        @MainActor static var access = ResultCaretAccess()
    }
    """#

    static let withoutLinesCaret = #"""

    struct LinesCaretAccess: Sendable {
        var focused: @Sendable (String, Bool) -> FieldIdentity? = { _, _ in nil }
        var caret: @Sendable (FieldIdentity) -> Int? = { _ in nil }
        var moveCaret: @Sendable (FieldIdentity, Int) -> Void = { _, _ in }
        var wasPressed: @Sendable (TimeInterval) -> Bool = { _ in false }
    }

    enum LinesCaret {
        @MainActor static var access = LinesCaretAccess()
    }
    """#

    static let swift = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import InputMethodKit
    import os

    final class SelectingField: NSObject, IMKTextInput {
        let app: String
        var text: String
        var selection: NSRange
        var selectsWhatItsRangeTook: Bool { ["com.google.Chrome", "com.tinyspeck.slackmacgap", "com.microsoft.VSCode"].contains(app) }
        var putsOverItsSelection: Bool { app == "com.microsoft.VSCode" }
        var tellsItsText = true
        var marked: NSRange?
        var undoSteps = 0
        var takesCaretFromEmptyMark = false
        var linesCommittedOverAMark = false
        var reads = 0
        var caretMoved = false
        var looksBeforeItSettles = 0
        var isSettling = false
        var toldBeforeAnUndo: (text: String, selection: NSRange)?

        init(app: String, text: String, selection: NSRange) {
            (self.app, self.text, self.selection) = (app, text, selection)
            super.init()
        }

        var length16: Int { (text as NSString).length }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let inserted = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let asked = replacementRange.location != NSNotFound && !putsOverItsSelection
            let range = asked ? held(replacementRange) : marked ?? selection
            let typed = marked == nil
            undoSteps = typed ? inserted.split(separator: " ").count : 1
            if !typed, inserted.contains(where: \.isNewline) { linesCommittedOverAMark = true }
            marked = nil
            let indents = typed && app == "com.microsoft.VSCode"
            let landed = indents ? inserted.replacingOccurrences(of: "\n", with: "\n    ") : inserted
            let toldStart = toldToTheInputMethod(NSRange(location: range.location, length: 0)).location
            text = (text as NSString).replacingCharacters(in: range, with: landed)
            selection = NSRange(location: range.location + (landed as NSString).length, length: 0)
            if typed, app == "com.tinyspeck.slackmacgap" {
                let short = toldStart + (inserted as NSString).length
                selection.location = (0...length16).last { toldToTheInputMethod(NSRange(location: $0, length: 0)).location <= short } ?? 0
            }
            if asked, selectsWhatItsRangeTook { selection = NSRange(location: range.location, length: (inserted as NSString).length) }
        }
        func toldOffset(of location: Int) -> Int {
            guard app == "com.tinyspeck.slackmacgap" else { return location }
            let lines = (text as NSString).substring(to: location).components(separatedBy: "\n")
            return lines.dropLast().reduce((lines.last! as NSString).length) { $0 + max(1, ($1 as NSString).length) }
        }
        var textToldToTheInputMethod: String {
            guard app == "com.tinyspeck.slackmacgap", !isSettling else { return text }
            let leading = text.prefix { $0.isNewline }.prefix(1)
            return leading + text.dropFirst(leading.count).replacingOccurrences(of: "\n", with: "\n\n")
        }
        func toldToTheInputMethod(_ range: NSRange) -> NSRange {
            guard app == "com.tinyspeck.slackmacgap", range.location != NSNotFound else { return range }
            func told(_ location: Int) -> Int {
                let breaks = (text as NSString).substring(to: location).filter(\.isNewline).count
                return location + breaks - (text.hasPrefix("\n") && location > 0 ? 1 : 0)
            }
            return NSRange(location: told(range.location), length: told(NSMaxRange(range)) - told(range.location))
        }
        func held(_ told: NSRange) -> NSRange {
            guard app == "com.tinyspeck.slackmacgap" else {
                let start = min(told.location, length16)
                return NSRange(location: start, length: min(told.length, length16 - start))
            }
            let places = (0...length16).map { toldToTheInputMethod(NSRange(location: $0, length: 0)).location }
            let start = places.lastIndex { $0 <= told.location } ?? 0, end = places.firstIndex { $0 >= NSMaxRange(told) } ?? length16
            return NSRange(location: start, length: max(0, end - start))
        }
        func takeToldOffset(_ offset: Int) {
            caretMoved = true
            if let location = location(told: offset) { selection = NSRange(location: location, length: 0) }
        }
        func location(told offset: Int) -> Int? { (0...length16).last { toldOffset(of: $0) == offset } }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
            let marking = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let asked = replacementRange.location != NSNotFound && !putsOverItsSelection
            let range = asked ? held(replacementRange) : marked ?? selection
            let length = (marking as NSString).length
            if length == 0, takesCaretFromEmptyMark, asked { selection = NSRange(location: replacementRange.location, length: 0) }
            guard length > 0 || marked != nil else { return }
            text = (text as NSString).replacingCharacters(in: range, with: marking)
            marked = length == 0 ? nil : NSRange(location: range.location, length: length)
            selection = NSRange(location: range.location + length, length: 0)
        }
        func selectedRange() -> NSRange {
            if let toldBeforeAnUndo { return toldBeforeAnUndo.selection }
            isSettling = looksBeforeItSettles > 0
            looksBeforeItSettles = max(0, looksBeforeItSettles - 1)
            return isSettling ? NSRange(location: length16, length: 0) : toldToTheInputMethod(selection)
        }
        func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            reads += 1
            let told = toldBeforeAnUndo?.text ?? textToldToTheInputMethod
            guard tellsItsText, range.location != NSNotFound, NSMaxRange(range) <= (told as NSString).length else { return nil }
            return NSAttributedString(string: (told as NSString).substring(with: range))
        }
        func length() -> Int { length16 }
        func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                            inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
        func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
            lineRect?.pointee = NSRect(x: 420, y: 560, width: 1, height: 18)
            return [:]
        }
        func validAttributesForMarkedText() -> [Any]! { [] }
        func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
        func selectMode(_ modeIdentifier: String!) {}
        func supportsUnicode() -> Bool { true }
        func bundleIdentifier() -> String! { app }
        func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
        func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
        func uniqueClientIdentifierString() -> String! { "selecting-\(app)" }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
            NSRect(x: 420, y: 560, width: 1, height: 18)
        }
    }

    @MainActor protocol PressRightMissing: AnyObject {}
    extension PressRightMissing {
        static var pressRight: @MainActor () -> Void {
            get { {} }
            set {}
        }
        static var pressForward: @MainActor (_ keyboard: KeyboardLayout?) -> Void {
            get { { _ in } }
            set {}
        }
        static var isInPageTerminal: @Sendable (_ app: String?) -> Bool {
            get { { _ in false } }
            set {}
        }
        static var watchClicks: @MainActor (_ clicked: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
            get { { _ in {} } }
            set {}
        }
    }
    extension AllInOneIMEInputController: PressRightMissing {}

    @MainActor
    enum ReplaceRound {
        static let slack = "com.tinyspeck.slackmacgap"

        static func run(_ way: String) {
            let name = String(way.dropFirst("replace-".count))
            OffMain.make()
            SecureInput.probe = { nil }
            OffMain.controller.chromiumApp = { $0 != "com.apple.TextEdit" }
            if let app = after("untold-", name) { return untold(app) }
            if name == "manylines" { return lines(slack, marking: false, (1...60).map { "line \($0)" }.joined(separator: "\n"), before: "") }
            if let way = after("put-", name) { return untold("com.microsoft.VSCode", thenPutting: way) }
            if name == "starting" { return starting() }
            if let way = after("undo-", name) { return undo(way) }
            if let before = after("history-", name) { return history(before) }
            if name == "line" { return line() }
            if name == "caretmark" { return caretMark() }
            if name == "empty" { return lines(slack, marking: false, "one\ntwo", before: "") }
            if name == "settling" { return lines(slack, marking: false, "one\ntwo", before: "", looksBeforeItSettles: 2) }
            if name == "blankfirst" { return lines(slack, marking: false, "\nabc\nde", before: "") }
            if name == "blankbelow" { return lines(slack, marking: false, "\nabc", before: "top\n") }
            if name == "terminal" { return overSelection("", "", byKey: false) }
            if name == "terminal-bykey" { return overSelection("", "", byKey: true) }
            if name == "editor" { return overSelection("ok ", " then", byKey: false) }
            if name == "editor-bykey" { return overSelection("ok ", " then", byKey: true) }
            if name == "shortlines" { return lines(slack, marking: false, "a\n\na", before: "a") }
            if name == "shortest" { return lines(slack, marking: false, "\na") }
            if name == "typedearly" { return lines(slack, marking: false, keyRecorded: .afterwards) }
            if name == "accepted" { return lines(slack, marking: false, keyRecorded: .before) }
            if name == "pressed" { return lines(slack, marking: false, pressed: true) }
            if let app = after("lines-key-", name) { return lines(app, marking: true) }
            if let app = after("lines-click-", name) { return lines(app, marking: false) }
            let byKey = after("bykey-", name)
            let longer = after("longer-", name) ?? byKey
            let moved = name == "moved"
            let field = field(moved || ["elsewhere", "left", "left-at-once"].contains(name) ? "com.google.Chrome" : longer ?? name)
            tellSelection(of: field)
            if name == "left" { leaveTheFieldAfterTheFirstLook() }
            if moved { field.selection = NSRange(location: 0, length: 0) }
            let selected = Composer.Selection(text: "woxiangchifan", range: 3..<16)
            let result = longer == nil ? "我想吃饭" : "a much longer answer than that"
            if byKey == nil {
                OffMain.controller.perform([.replaceSelection(result, selected)], client: field)
            } else {
                OffMain.controller.replaceRange(result, range: 3..<16, in: field, duringKey: true, marking: true)
            }
            if name == "left-at-once" { OffMain.controller.deactivateServer(field) }
            if name == "elsewhere" { field.selection = NSRange(location: 3, length: 2) }
            OffMain.pump(0.8)
            OffMain.say("replaced", field.text)
            OffMain.say("undoSteps", field.undoSteps)
            OffMain.say("selected", (field.text as NSString).substring(with: field.selection))
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
        }

        static func press(_ characters: String, _ plain: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags, _ field: SelectingField) {
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: plain,
                                       isARepeat: false, keyCode: code)!
            _ = OffMain.controller.handle(key, client: field)
        }

        static func starting() {
            let count = OffMainCount()
            AllInOneIMEInputController.focusedFieldReaders.isSecure = { _ in
                count.add("asked")
                return count.get("asked") < 3 ? nil : false
            }
            OffMain.controller.electronApp = { _ in true }
            let field = field("com.microsoft.VSCode")
            OffMain.controller.clientOverride = field
            OffMain.controller.activateServer(field)
            OffMain.pump(0.3)
            func selectionTold() -> String {
                press("@", "@", 19, .shift, field)
                let told = OffMain.controller.composer.selection?.text ?? "none"
                press("\u{1B}", "\u{1B}", 53, [], field)
                OffMain.pump(0.1)
                (field.text, field.selection) = ("ok woxiangchifan then", NSRange(location: 3, length: 13))
                return told
            }
            OffMain.say("early", selectionTold())
            OffMain.pump(4)
            OffMain.say("later", selectionTold())
            OffMain.say("asked", count.get("asked"))
        }

        static func line() {
            let field = SelectingField(app: "com.microsoft.VSCode", text: "ok ", selection: NSRange(location: 3, length: 0))
            OffMain.controller.perform([.commit("three more words")], client: field)
            OffMain.pump(0.2)
            OffMain.say("text", field.text)
            OffMain.say("undoSteps", field.undoSteps)
        }

        static func caretMark() {
            let field = SelectingField(app: "com.google.Chrome", text: "ok ", selection: NSRange(location: 3, length: 0))
            field.takesCaretFromEmptyMark = true
            tellCaret(of: field)
            OffMain.controller.perform([.commit("one\ntwo"), .moveCaret(back: 4)], client: field)
            OffMain.pump(0.3)
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("moved", field.caretMoved)
            OffMain.say("typedOn", field.text.replacingOccurrences(of: "\n", with: "|"))
        }

        enum KeyRecorded { case before, afterwards }

        static func lines(_ app: String, marking: Bool, _ text: String = "if a {\n    b\n\n}", before: String = "ok ",
                          pressed: Bool = false, looksBeforeItSettles: Int = 0, keyRecorded: KeyRecorded? = nil) {
            let field = SelectingField(app: app, text: before, selection: NSRange(location: (before as NSString).length, length: 0))
            let controller = OffMain.controller!
            let recordedPress = LinesCaret.access.wasPressed
            tellCaret(of: field, pressed: pressed)
            if keyRecorded != nil { LinesCaret.access.wasPressed = recordedPress }
            if keyRecorded == .before { RecentInput.shared.seen(.key) }
            if marking, app != "com.apple.TextEdit" {
                _ = controller.commitText(text, marking: true, pastedOver: false, in: field)
            } else {
                controller.perform([.commit(text)], client: field)
            }
            if keyRecorded == .afterwards { RecentInput.shared.seen(.key) }
            field.looksBeforeItSettles = looksBeforeItSettles
            OffMain.pump(0.6)
            OffMain.say("moved", field.caretMoved)
            OffMain.say("reads", field.reads)
            OffMain.say("linesCommittedOverAMark", field.linesCommittedOverAMark)
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text.replacingOccurrences(of: "\n", with: "|"))
        }

        static func overSelection(_ before: String, _ after: String, byKey: Bool) {
            let selected = NSRange(location: (before as NSString).length, length: 4), result = "one\ntwo"
            let field = SelectingField(app: "com.microsoft.VSCode", text: before + "echo" + after, selection: selected)
            if byKey {
                OffMain.controller.replaceRange(result, range: selected.location..<NSMaxRange(selected), in: field, duringKey: true, marking: true)
            } else {
                let selection = Composer.Selection(text: "echo", range: selected.location..<NSMaxRange(selected))
                OffMain.controller.perform([.replaceSelection(result, selection)], client: field)
            }
            OffMain.pump(0.8)
            OffMain.say("text", field.text.replacingOccurrences(of: "\n", with: "|"))
            OffMain.say("linesCommittedOverAMark", field.linesCommittedOverAMark)
        }

        static func history(_ name: String) {
            let lines = "alpha one\nbeta two\ngamma three"
            let field = SelectingField(app: "com.tinyspeck.slackmacgap", text: name, selection: NSRange(location: 0, length: 0))
            field.selection.location = field.length16
            let controller = OffMain.controller!
            controller.passwordField = { false }
            controller.services.clipboardHistory = ClipboardHistoryServices(
                state: { .recording }, items: { [ClipboardHistoryItem(text: lines, copiedAt: Date())] }, canPassPasteKey: { true })
            controller.peekClipboard = { .text(lines) }
            tellCaret(of: field)
            controller.clientOverride = field
            controller.activateServer(field)
            OffMain.pump(0.3)
            press("\u{16}", "v", 9, .control, field)
            OffMain.say("shown", OffMain.pump(3) { controller.session.clipboardShown })
            OffMain.pump(0.2)
            press("\r", "\r", 36, [], field)
            OffMain.pump(0.5)
            OffMain.say("text", field.text.replacingOccurrences(of: "\n", with: "|"))
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text.replacingOccurrences(of: "\n", with: "|"))
        }

        static func tellCaret(of field: SelectingField, pressed: Bool = false) {
            nonisolated(unsafe) let field = field
            LinesCaret.access.focused = { _, _ in FieldIdentity(element: "field" as CFString) }
            LinesCaret.access.wasPressed = { _ in pressed }
            LinesCaret.access.caret = { _ in DispatchQueue.main.sync { field.toldOffset(of: field.selection.location) } }
            LinesCaret.access.moveCaret = { _, offset in DispatchQueue.main.sync { field.takeToldOffset(offset) } }
        }

        static func tellSelection(of field: SelectingField) {
            nonisolated(unsafe) let field = field
            ResultCaret.access.focused = { _, _ in FieldIdentity(element: "field" as CFString) }
            ResultCaret.access.wasPressed = { _ in false }
            ResultCaret.access.selected = { _ in
                DispatchQueue.main.sync {
                    let range = field.selection
                    return range.length == 0 ? nil : ResultCaretAccess.Selected(text: (field.text as NSString).substring(with: range),
                                                                               end: NSMaxRange(range))
                }
            }
            ResultCaret.access.moveCaret = { _, offset in
                DispatchQueue.main.sync { field.selection = NSRange(location: offset, length: 0) }
            }
        }

        static func leaveTheFieldAfterTheFirstLook() {
            let looks = OSAllocatedUnfairLock(initialState: 0)
            let selected = ResultCaret.access.selected
            ResultCaret.access.focused = { _, _ in
                FieldIdentity(element: (looks.withLock { $0 += 1; return $0 } == 1 ? "field" : "another") as CFString)
            }
            ResultCaret.access.selected = { field in
                field == FieldIdentity(element: "field" as CFString) ? nil : selected(field)
            }
        }

        static func after(_ prefix: String, _ name: String) -> String? {
            name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : nil
        }

        static func field(_ app: String) -> SelectingField {
            SelectingField(app: app, text: "ok woxiangchifan then", selection: NSRange(location: 3, length: 13))
        }

        static var presses = 0, isInFront = true
        static var click: (@MainActor () -> Void)?

        static func collapse(_ field: SelectingField) {
            field.selection = NSRange(location: NSMaxRange(field.selection), length: 0)
        }

        static func put(_ way: String, in field: SelectingField) {
            nonisolated(unsafe) let field = field
            let controller = OffMain.controller!
            controller.keysReachField = { _ in isInFront }
            controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 2_000_000) }
            controller.typeOutRandom = { 0.99 }
            AllInOneIMEInputController.isInPageTerminal = { _ in way == "terminal" }
            AllInOneIMEInputController.watchClicks = { clicked in
                click = clicked
                return {}
            }
            AllInOneIMEInputController.pressRight = {
                presses += 1
                switch way {
                case "stays": return
                case "clicked":
                    controller.pointerDown()
                    click?()
                case "appleft": isInFront = false
                case "fieldleft": controller.deactivateServer(field)
                default: break
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { collapse(field) }
            }
            switch way {
            case "character": controller.apply([.commit("?")], client: field)
            case "typed": controller.apply([.typeOut("two words")], client: field)
            case "caret": controller.apply([.commit("()"), .moveCaret(back: 1, after: "()")], client: field)
            default: controller.apply([.commit("two words")], client: field)
            }
            if way == "gone" { collapse(field) }
            OffMain.pump(way == "stays" ? 2.5 : 1)
            OffMain.say("presses", presses)
            OffMain.say("told", controller.notice != nil)
            guard !["stays", "clicked", "appleft", "fieldleft"].contains(way) else { return }
            let text = field.text
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
            field.text = text
        }

        static func untold(_ app: String, thenPutting way: String? = nil) {
            let field = field(app)
            field.tellsItsText = false
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: 0, context: nil, characters: "@", charactersIgnoringModifiers: "@", isARepeat: false, keyCode: 19)!
            _ = OffMain.controller.handle(key, client: field)
            OffMain.pump(0.5)
            OffMain.say("composing", OffMain.controller.composer.isComposing)
            if let way { put(way, in: field) }
            OffMain.say("text", field.text)
        }
    }
    """#
}
