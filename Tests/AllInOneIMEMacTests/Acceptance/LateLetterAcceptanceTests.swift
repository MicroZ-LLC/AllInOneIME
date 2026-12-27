import Foundation
import Testing

@Suite(.serialized)
struct LateLetterAcceptanceTests {
    private static let words = ["letter", "shift", "space"], apps = ["quick", "slow"]
    private static let others = ["return", "escape", "left", "right", "down", "up", "tab", "backspace", "commandA", "controlA", "optionA"]

    private func number(_ key: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
        try #require(report[key].flatMap(Int.init), "no \(key): \(report)", sourceLocation: sourceLocation)
    }

    private func expectEachWordAsTypedSlowly(_ report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(report["letter.slowly"] == "women|", "the premise (women typed slowly into the panel): \(report)", sourceLocation: sourceLocation)
        for word in Self.words {
            let slowly = try #require(report["\(word).slowly"], "\(report)", sourceLocation: sourceLocation)
            try #require(slowly != report["\(word).without"], "the premise (\(word): a lost key shows): \(report)", sourceLocation: sourceLocation)
            for app in Self.apps {
                #expect(report["\(word).\(app)"] == slowly, "\(word), an app that is \(app): \(report)", sourceLocation: sourceLocation)
            }
        }
        for word in Self.words {
            for app in Self.apps {
                let tries = try number("\(word).\(app).tries", in: report, sourceLocation: sourceLocation)
                #expect(tries == 2, "\(word), \(app): the main thread was never late in the way meant: \(report)", sourceLocation: sourceLocation)
            }
        }
    }

    private func expectTheWordOnceNearTheLimit(_ report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(report["typed"] == "women|", "the second letter was lost, typed twice or out of its place: \(report)", sourceLocation: sourceLocation)
        let before = try number("before", in: report, sourceLocation: sourceLocation)
        let after = try number("after", in: report, sourceLocation: sourceLocation)
        #expect(before > 0 && after > 0, "the main thread was never let go on both sides of the limit: \(report)", sourceLocation: sourceLocation)
    }

    @Test func aKeyThatTypesIsLeftToTheAppAndTypedOnceInItsPlaceWhenTheMainThreadGetsToItTooLate() throws {
        let report = try ControllerOffMainChild.run("tap-late-not-begun")
        try expectEachWordAsTypedSlowly(report)
        for word in Self.words {
            for app in Self.apps { #expect(report["\(word).\(app).passed"] == "2", "\(word), \(app): the tap kept the key: \(report)") }
        }
    }

    @Test func aKeyThatThePanelRefusesTooLateIsTypedOnceInItsPlace() throws {
        try expectEachWordAsTypedSlowly(ControllerOffMainChild.run("tap-late-refused"))
    }

    @Test func aKeyThatThePanelTakesTooLateIsHandledOnce() throws {
        try expectEachWordAsTypedSlowly(ControllerOffMainChild.run("tap-late-taken"))
    }

    @Test func aLetterTypedThroughASuggestionIsTypedOnceInItsPlaceWhenTheMainThreadIsLate() throws {
        let report = try ControllerOffMainChild.run("tap-late-suggestion")
        try #require(report["slowly"] == "Say hello", "the premise (l and o typed slowly after Say hel, a suggestion showing): \(report)")
        for way in ["notBegun", "refused"] {
            for app in Self.apps {
                #expect(report["\(way).\(app)"] == "Say hello", "\(way), an app that is \(app): \(report)")
                #expect(try number("\(way).\(app).tries", in: report) == 2, "\(way), \(app): the main thread was never late in the way meant: \(report)")
            }
        }
    }

    @Test func aLetterTheMainThreadGetsToCloseToTheLimitIsTypedOnce() throws {
        try expectTheWordOnceNearTheLimit(ControllerOffMainChild.run("tap-late-near-not-begun"))
    }

    @Test func aLetterRefusedCloseToTheLimitIsTypedOnce() throws {
        try expectTheWordOnceNearTheLimit(ControllerOffMainChild.run("tap-late-near-refused"))
    }

    @Test func aLetterTakenCloseToTheLimitIsHandledOnce() throws {
        try expectTheWordOnceNearTheLimit(ControllerOffMainChild.run("tap-late-near-taken"))
    }

    @Test func keysOfThePanelAndShortcutsWithoutAnAnswerInTimeAreStillKeptFromTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-late-kept")
        for key in Self.others {
            for way in ["notBegun", "refused"] { #expect(report["\(key).\(way)"] == "kept", "\(key), \(way): \(report)") }
        }
    }
}
