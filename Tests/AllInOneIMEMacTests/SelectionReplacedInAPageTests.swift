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

    static let swift = #"""
    import AllInOneIMECore
    import AppKit
    import InputMethodKit
    import os

    final class SelectingField: NSObject, IMKTextInput {
        let app: String
        var text: String
        var selection: NSRange
        var selectsWhatItsRangeTook: Bool { ["com.google.Chrome", "com.tinyspeck.slackmacgap", "com.microsoft.VSCode"].contains(app) }
        var marksOverItsSelection: Bool { app == "com.microsoft.VSCode" }
        var tellsItsText = true
        var marked: NSRange?

        init(app: String, text: String, selection: NSRange) {
            (self.app, self.text, self.selection) = (app, text, selection)
            super.init()
        }

        var length16: Int { (text as NSString).length }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let inserted = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let asked = replacementRange.location != NSNotFound
            let range = asked ? replacementRange : marked ?? selection
            marked = nil
            text = (text as NSString).replacingCharacters(in: range, with: inserted)
            selection = NSRange(location: range.location + (inserted as NSString).length, length: 0)
            if asked, selectsWhatItsRangeTook { selection = NSRange(location: range.location, length: (inserted as NSString).length) }
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
            let marking = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let asked = replacementRange.location != NSNotFound && !marksOverItsSelection
            let range = asked ? replacementRange : marked ?? selection
            let length = (marking as NSString).length
            guard length > 0 || marked != nil else { return }
            text = (text as NSString).replacingCharacters(in: range, with: marking)
            marked = length == 0 ? nil : NSRange(location: range.location, length: length)
            selection = NSRange(location: range.location + length, length: 0)
        }
        func selectedRange() -> NSRange { selection }
        func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            guard tellsItsText, range.location != NSNotFound, NSMaxRange(range) <= length16 else { return nil }
            return NSAttributedString(string: (text as NSString).substring(with: range))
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

    @MainActor
    enum ReplaceRound {
        static func run(_ way: String) {
            let name = String(way.dropFirst("replace-".count))
            OffMain.make()
            OffMain.controller.chromiumApp = { $0 != "com.apple.TextEdit" }
            if let app = after("untold-", name) { return untold(app) }
            let longer = after("longer-", name)
            let moved = name == "moved"
            let field = field(moved || ["elsewhere", "left", "left-at-once"].contains(name) ? "com.google.Chrome" : longer ?? name)
            tellSelection(of: field)
            if name == "left" { leaveTheFieldAfterTheFirstLook() }
            if moved { field.selection = NSRange(location: 0, length: 0) }
            let selected = Composer.Selection(text: "woxiangchifan", range: 3..<16)
            let result = longer == nil ? "我想吃饭" : "a much longer answer than that"
            OffMain.controller.perform([.replaceSelection(result, selected)], client: field)
            if name == "left-at-once" { OffMain.controller.deactivateServer(field) }
            if name == "elsewhere" { field.selection = NSRange(location: 3, length: 2) }
            OffMain.pump(0.8)
            OffMain.say("replaced", field.text)
            OffMain.say("selected", (field.text as NSString).substring(with: field.selection))
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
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

        static func untold(_ app: String) {
            let field = field(app)
            field.tellsItsText = false
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: 0, context: nil, characters: "@", charactersIgnoringModifiers: "@", isARepeat: false, keyCode: 19)!
            _ = OffMain.controller.handle(key, client: field)
            OffMain.pump(0.5)
            OffMain.say("composing", OffMain.controller.composer.isComposing)
            OffMain.say("text", field.text)
        }
    }
    """#
}
