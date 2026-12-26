import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct SelectionReplacedInAPageTests {
    static let ways = ["com.google.Chrome", "com.apple.TextEdit"]

    @Test(arguments: ways)
    func theCaretComesAfterTheResultAndTypingGoesOnThere(_ app: String) throws {
        let report = try ControllerOffMainChild.run("replace-\(app)")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
        #expect(report["selected"] == "", "the result is still selected: \(report)")
        #expect(report["typedOn"] == "ok 我想吃饭x then", "the next letter went in place of the result: \(report)")
    }

    @Test func aSelectionThatMovedMeanwhileIsStillReplacedWhereItWas() throws {
        let report = try ControllerOffMainChild.run("replace-moved")
        #expect(report["replaced"] == "ok 我想吃饭 then", "\(report)")
    }
}

enum SelectionReplacedHarness {
    static let swift = #"""
    import AllInOneIMECore
    import AppKit
    import InputMethodKit

    final class SelectingField: NSObject, IMKTextInput {
        let app: String
        var text: String
        var selection: NSRange
        var selectsItsOldRangeAgain: Bool { app == "com.google.Chrome" }

        init(app: String, text: String, selection: NSRange) {
            (self.app, self.text, self.selection) = (app, text, selection)
            super.init()
        }

        var length16: Int { (text as NSString).length }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let inserted = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let old = selection
            let asked = replacementRange.location != NSNotFound
            let range = asked ? replacementRange : selection
            text = (text as NSString).replacingCharacters(in: range, with: inserted)
            selection = NSRange(location: range.location + (inserted as NSString).length, length: 0)
            if asked, selectsItsOldRangeAgain { selection = NSIntersectionRange(old, NSRange(location: 0, length: length16)) }
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
        func selectedRange() -> NSRange { selection }
        func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            guard range.location != NSNotFound, NSMaxRange(range) <= length16 else { return nil }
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
            let moved = name == "moved"
            OffMain.make()
            let letters = NSRange(location: 3, length: 13)
            let field = SelectingField(app: moved ? "com.google.Chrome" : name, text: "ok woxiangchifan then", selection: letters)
            if moved { field.selection = NSRange(location: 0, length: 0) }
            let selected = Composer.Selection(text: "woxiangchifan", range: 3..<16)
            OffMain.controller.perform([.replaceSelection("我想吃饭", selected)], client: field)
            OffMain.pump(0.3)
            OffMain.say("replaced", field.text)
            OffMain.say("selected", (field.text as NSString).substring(with: field.selection))
            field.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
            OffMain.say("typedOn", field.text)
        }
    }
    """#
}
