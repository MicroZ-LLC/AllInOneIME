import Foundation
import Testing

@Suite(.serialized)
struct EmptiedBoxReadsAcceptanceTests {
    typealias Source = TeamsAtAccessibilityCaretSourceTests

    private static let ways = Result { try ControllerOffMainChild.run("tap-box-ways") }
    private static let boxes = Result { try ControllerOffMainChild.run("tap-box-empty") }
    private static let unread = Result { try ControllerOffMainChild.run("tap-box-unread") }
    private static let afterReturn = Result { try ControllerOffMainChild.run("tap-box-after-return") }
    private static let guardedReturn = Result { try ControllerOffMainChild.run("tap-box-guarded-return") }

    private func times(_ report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws -> [Double] {
        try #require(report["times"], "\(report)", sourceLocation: sourceLocation).split(separator: ",").compactMap { Double($0) }
    }

    private func expectTheThreeReads(_ report: [String: String], after question: String,
                                     sourceLocation: SourceLocation = #_sourceLocation) throws {
        let times = try times(report, sourceLocation: sourceLocation)
        #expect(times.count == 3, "\(times.count) reads after \(question), not three: \(report)", sourceLocation: sourceLocation)
        for (time, due) in zip(times, [0.1..<0.4, 0.4..<1.0, 1.0..<1.8]) {
            #expect(due.contains(time), "a read \(time) s after \(question), due from \(due.lowerBound) s on: \(report)", sourceLocation: sourceLocation)
        }
        #expect(report["onMain"] == "0", "the box was read on the main thread: \(report)", sourceLocation: sourceLocation)
    }

    @Test func chromiumAppsAreTheOnesThatEmptyABoxUnseen() throws {
        let report = try ControllerOffMainChild.run("tap-box-apps")
        for app in ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "com.tencent.xinWeChat"] {
            #expect(report[app] == "true", "\(app) is a Chromium app: \(report)")
        }
        for app in ["com.apple.Safari", "com.apple.Terminal", "com.apple.TextEdit", "com.apple.finder", "none", "unnamed"] {
            #expect(report[app] == "false", "\(app) isn't a Chromium app: \(report)")
        }
    }

    @Test(arguments: ["return", "keypadEnter", "commandReturn", "controlReturn", "click", "focus"])
    func theMagicKeyOpensItsListInABoxThatThePageEmptied(_ way: String) throws {
        let report = try Self.ways.get()
        #expect(report[way] == "list", "after \(way): \(report)")
    }

    @Test func inABoxThatStillHoldsItsTextTheMagicKeyTypesItsCharacter() throws {
        let report = try Self.ways.get()
        #expect(report["notEmptied"] == "character", "\(report)")
    }

    @Test func aClickAloneOpensNothingBeforeAccessibilityAnswered() throws {
        let report = try Self.ways.get()
        #expect(report["clickAtOnce"] == "character", "\(report)")
    }

    @Test(arguments: ["noFocus", "AXSubrole", "AXSelectedTextRange", "AXPosition", "AXSize", "AXNumberOfCharacters", "AXValue",
                      "AXDOMClassList", "selectedSpace", "codeEditor"])
    func afterReturnTheListOpensThoughAccessibilityFails(_ part: String) throws {
        let report = try Self.afterReturn.get()
        #expect(report["failing.\(part)"] == "list", "\(part) couldn't be read after Return: \(report)")
    }

    @Test func afterReturnTheListOpensBeforeAccessibilityAnswered() throws {
        let report = try Self.afterReturn.get()
        #expect(report["atOnce"] == "list", "\(report)")
    }

    @Test func afterReturnTextThatALaterReadFindsCounts() throws {
        let report = try Self.afterReturn.get()
        #expect(report["filledTheSecondTime"] == "character", "the first read found nothing, the second found text: \(report)")
        #expect(report["foundTheSecondTime"] == "character", "the first read failed, the second found text: \(report)")
    }

    @Test(arguments: ["secureInput", "passwordField"])
    func aReturnInAPasswordFieldOrWithSecureInputOnKeepsNothing(_ guarded: String) throws {
        let report = try Self.guardedReturn.get()
        try #require(report["plain.answer"] == "list" && report["plain.fieldAsked"].flatMap { Int($0) } ?? 0 > 0 && report["plain.boxRead"] != "0",
                     "the premise (without a guard the Return reads the field and the box): \(report)")
        #expect(report["\(guarded).answer"] == "character", "\(guarded): \(report)")
        #expect(report["\(guarded).fieldAsked"] == "0", "\(guarded): the Return asked the field: \(report)")
        #expect(report["\(guarded).boxRead"] == "0", "\(guarded): the box was read: \(report)")
    }

    @Test func theBoxIsReadThreeTimesAfterTheQuestionOffTheMainThread() throws {
        try expectTheThreeReads(try ControllerOffMainChild.run("tap-box-times"), after: "Return")
    }

    @Test func aNewerQuestionEndsTheReadsOfTheOlder() throws {
        let report = try ControllerOffMainChild.run("tap-box-newer")
        #expect(["0", "1"].contains(report["before"]), "more than one read in the first 0.2 s: \(report)")
        try expectTheThreeReads(report, after: "the click, 0.2 s after Return")
    }

    @Test func secureInputIsAskedAgainBeforeEachRead() throws {
        let report = try ControllerOffMainChild.run("tap-box-secure")
        #expect(report["readsWhileOn"] == "0", "the box was read with secure input on: \(report)")
        #expect(report["readsAfterReturn"] == "0", "the box was read after Return with secure input on: \(report)")
        #expect(report["answerWhileOn"] == "character", "an answer with secure input on: \(report)")
        let times = try times(report)
        #expect(times.count == 1 && times.allSatisfy { $0 >= 1 }, "only the third read comes after secure input went off: \(report)")
        #expect(report["answerOnceOff"] == "list", "\(report)")
    }

    @Test func aPasswordFieldsTextIsNeverCounted() throws {
        let report = try ControllerOffMainChild.run("tap-box-password")
        for name in ["empty", "dots", "space"] {
            #expect(report["\(name).counted"] == "0", "a password field (\(name)) was counted: \(report)")
            #expect(report["\(name).countedAfterReturn"] == "0", "a password field (\(name)) was counted after Return: \(report)")
            #expect(report["\(name).answer"] == "character", "a password field (\(name)) was told as emptied: \(report)")
        }
    }

    @Test func aPasswordFieldThatGetsTheFocusDuringTheReadIsNotCounted() throws {
        let report = try ControllerOffMainChild.run("tap-box-password-later")
        try #require(report["caretRead"] == "1", "the premise (the focus moves on once the caret of the box was read): \(report)")
        #expect(report["counted"] == "0", "the text of the password field the focus moved to was counted: \(report)")
    }

    @Test(arguments: ["noFocus", "AXSubrole", "AXSelectedTextRange", "AXPosition", "AXSize", "AXNumberOfCharacters", "AXValue",
                      "AXDOMClassList", "selectedSpace", "codeEditor"])
    func whatCouldNotBeReadIsNotTold(_ part: String) throws {
        let report = try Self.unread.get()
        #expect(report["never.\(part)"] == "character", "told as emptied, though \(part) couldn't be read: \(report)")
        #expect(report["later.\(part)"] == "list", "a later read without \(part) took back the answer of the first: \(report)")
    }

    @Test func aLaterReadCorrectsTheFirst() throws {
        let report = try Self.unread.get()
        #expect(report["readTheSecondTime"] == "list", "the first read failed, the second found the box empty: \(report)")
        #expect(report["filledTheSecondTime"] == "character", "the second read found text in the box: \(report)")
    }

    @Test(arguments: ["nothing", "lineBreak", "space", "noBreakSpace", "zeroWidthSpace", "byteOrderMarkAndLineBreak", "smallestBox"])
    func aBoxWithTheCaretAtTheStartAndNothingToSeeInItIsEmpty(_ box: String) throws {
        let report = try Self.boxes.get()
        #expect(report["empty.\(box)"] == "list", "\(box): \(report)")
    }

    @Test(arguments: ["letter", "letterAndLineBreak", "textStillThere", "caretBeforeText", "caretAfterAnUnseenCharacter",
                      "caretInTheSecondLine", "hiddenField", "narrow", "low"])
    func aBoxThatFailsOneOfTheThreeIsNotEmpty(_ box: String) throws {
        let report = try Self.boxes.get()
        #expect(report["not.\(box)"] == "character", "\(box): \(report)")
        #expect(report["notAfterReturn.\(box)"] == "character", "\(box), after Return: \(report)")
    }

    @Test func upTo64CharactersNobodySeesLeaveABoxEmpty() throws {
        let report = try ControllerOffMainChild.run("tap-box-more-unseen")
        for box in ["zeroWidthSpaces", "lineBreaks", "mixed", "64"] {
            #expect(report[box] == "list", "characters nobody sees (\(box)): \(report)")
        }
        #expect(report["65"] == "character", "65 characters nobody sees: \(report)")
    }

    private func body(of function: String, in file: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let text = try Source.read(file)
        let start = try #require(text.range(of: "func \(function)("), "\(file) has no function \(function)", sourceLocation: sourceLocation)
        return try #require(Source.balanced(in: text, from: start.upperBound), "\(function) has no body", sourceLocation: sourceLocation)
    }

    @Test func theShellSaysYesForChromiumApps() throws {
        let services = try Source.read("SessionServices+Mac.swift")
        let line = try #require(services.split(separator: "\n").first { $0.contains("services.emptiedUnseen =") },
                                "the shell never tells the session which apps empty a box unseen")
        #expect(line.contains("chromiumApps.isChromium("), "\(line)")
    }

    @Test func theReadsAreScheduledAndMadeInTheBackground() throws {
        let body = try body(of: "readWhetherEmptied", in: "AccessibilityCaretOffset.swift")
        let read = try #require(body.range(of: "FocusedField.tellsEmpty("), "\(body)")
        let background = try #require(body.range(of: "DispatchQueue.global"), "the read must run on a background queue: \(body)")
        #expect(background.upperBound <= read.lowerBound, "the background queue comes before the read: \(body)")
        #expect(body[background.upperBound..<read.lowerBound].contains("SecureInput.isOn"),
                "secure input is asked again on the background queue, before the read: \(body)")
        #expect(body[read.upperBound...].contains("DispatchQueue.main.async"), "the answer goes back on the main thread: \(body)")
        #expect(!body.contains("DispatchQueue.main.sync"), "nothing may wait on the main thread: \(body)")
    }

    @Test func aPasswordFieldIsRefusedBeforeAnythingIsCounted() throws {
        let body = try body(of: "tellsEmpty", in: "FocusedField.swift")
        let refused = try #require(body.range(of: "aretOffset("), "the caret's read refuses a password field: \(body)")
        #expect(body.ranges(of: "element(in:").count == 1, "one element is asked for, and read to the end: \(body)")
        for counted in ["kAXNumberOfCharactersAttribute", "kAXValueAttribute"] {
            let range = try #require(body.range(of: counted), "\(counted): \(body)")
            #expect(refused.upperBound <= range.lowerBound, "\(counted) is read before a password field is refused: \(body)")
        }
        #expect(!body.contains("systemWideElement"), "it must go through the asked app's own element: \(body)")
        #expect(!body.contains("log."), "what the box holds is never logged: \(body)")
    }
}
