import Foundation
import Testing

@Suite(.serialized)
struct FastKeysOrderAcceptanceTests {
    typealias Source = TeamsAtAccessibilityCaretSourceTests

    static let limit = 0.15

    private func number(_ key: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws -> Double {
        try #require(report[key].flatMap(Double.init), "no \(key): \(report)", sourceLocation: sourceLocation)
    }

    private func enoughTries(_ report: [String: String], _ key: String = "tries", sourceLocation: SourceLocation = #_sourceLocation) throws {
        let tries = try number(key, in: report, sourceLocation: sourceLocation)
        try #require(tries >= 3, "the machine was too slow to hand the letters over in time: \(report)", sourceLocation: sourceLocation)
    }

    @Test func escapeRightAfterALetterIsAnsweredOnlyOnceTheLetterHasCome() throws {
        let report = try ControllerOffMainChild.run("tap-order-first")
        try enoughTries(report)
        #expect(report["early"] == "0", "Escape was answered before the letter had come: \(report)")
        #expect(report["orders"] == "letter,escape", "the order the keys were handled in: \(report)")
        #expect(report["passed"] == "0", "Escape reached the app: \(report)")
        #expect(try number("soonest", in: report) < Self.limit, "the letter came, and Escape still waited for its time to be over: \(report)")
    }

    @Test func whenTheLetterNeverComesEscapeGoesOnToTheAppBehindItAfter150To300Milliseconds() throws {
        let report = try ControllerOffMainChild.run("tap-order-never")
        let shortest = try number("shortest", in: report)
        #expect(shortest >= Self.limit, "Escape didn't wait for the letter: \(report)")
        #expect(shortest <= 0.3, "Escape waited too long for a letter that never comes: \(report)")
        #expect(report["asked"] == "0", "the panel was asked for Escape, before a letter that may still come: \(report)")
        #expect(report["passed"] == "5", "Escape, five times pressed behind a letter, didn't go on to the app: \(report)")
    }

    @Test func whenNothingIsOnItsWayThePanelIsAskedAtOnce() throws {
        let report = try ControllerOffMainChild.run("tap-order-nothing")
        for name in ["nothing", "handedOver", "expired", "command", "control", "keyUp", "ours", "otherField"] {
            for key in ["escape", "letter"] {
                #expect(try number("\(name).\(key)", in: report) < 0.05, "\(name): the \(key) waited for nothing: \(report)")
                #expect(report["\(name).\(key).kept"] == "4", "\(name): the panel didn't get the \(key) each of four times: \(report)")
            }
        }
    }

    @Test func ofTwoLettersBothMustHaveComeAndALaterOneEndsTheWait() throws {
        let report = try ControllerOffMainChild.run("tap-order-two")
        try enoughTries(report)
        #expect(report["early"] == "0", "Escape was answered with a letter still on its way: \(report)")
        #expect(report["orders"] == "letter,letter,escape", "the order the keys were handled in: \(report)")
        try enoughTries(report, "laterTries")
        #expect(try number("laterSoonest", in: report) < Self.limit, "the later letter came, and Escape still waited for the earlier one: \(report)")
    }

    @Test func panelKeysBehindALetterGoOnToTheAppWhileTheMainThreadIsHeldUp() throws {
        let report = try ControllerOffMainChild.run("tap-order-held")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["asked"] == "0", "the panel was asked for a key while the letter before it had not come: \(report)")
        #expect(report["passed"] == "8", "four panel keys, down and up, didn't all follow the letter to the app: \(report)")
    }

    @Test func aLetterThatThePanelLeavesToTheAppIsWaitedForToo() throws {
        let report = try ControllerOffMainChild.run("tap-order-left")
        try enoughTries(report)
        #expect(report["early"] == "0", "Escape was answered before the letter the panel had left to the app came: \(report)")
        #expect(report["orders"] == "letter,escape", "the order the keys were handled in: \(report)")
    }

    @Test func aShortcutOfTheSameKeyThatComesDoesNotEndTheWaitForTheLetter() throws {
        let report = try ControllerOffMainChild.run("tap-order-shortcut")
        try enoughTries(report)
        #expect(report["early"] == "0", "Escape was answered once ⌃A had come, before the letter a had: \(report)")
        #expect(report["orders"] == "letter,escape", "the order the keys were handled in: \(report)")
    }

    @Test func keysTypedVeryFastOverASelectionDoWhatTheyDoWhenTypedSlowly() throws {
        let report = try ControllerOffMainChild.run("tap-order-selection")
        #expect(report["slow"] == "hello 0+5, list closed", "the premise (Escape leaves the selected text as it is): \(report)")
        #expect(report["fast"] == report["slow"], "the letter came after Escape, which had been pressed after it: \(report)")
    }

    @Test func aLetterTypedThroughASuggestionStaysBeforeTheRestThatTabPutsIn() throws {
        let report = try ControllerOffMainChild.run("tap-order-suggestion")
        #expect(report["slow"] == "Say hello there", "the premise (after hel the suggestion is lo there: l, then Tab for the rest): \(report)")
        #expect(report["fast"] == report["slow"], "Tab, pressed right after the letter, put the rest in before it: \(report)")
    }

    @Test func escapeWaitsForAKeyThatTheMainThreadLeftToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-order-three")
        try enoughTries(report)
        #expect(report["early"] == "0", "Escape was answered before the second key, left to the app, had come: \(report)")
        #expect(report["orders"] == "first,second,last", "the order the keys were handled in: \(report)")
        #expect(report["passed"] == "0", "Escape, the panel's own, reached the app: \(report)")
        #expect(try number("soonest", in: report) < Self.limit, "the second key came, and Escape still waited for its time to be over: \(report)")
    }

    @Test func aLetterFollowsAKeyOnItsWayAtOnceAndEscapeWaitsForBoth() throws {
        let report = try ControllerOffMainChild.run("tap-order-follow")
        try enoughTries(report)
        let tries = try number("tries", in: report)
        #expect(try number("followed", in: report) == tries, "the panel took the letter, before the key that was pressed before it: \(report)")
        #expect(try number("soonest", in: report) < 0.05, "the letter waited: \(report)")
        #expect(try number("asked", in: report) == 2 * tries, "asked for the key before it and for Escape, never for the letter: \(report)")
        #expect(report["early"] == "0", "Escape was answered with the letter still on its way: \(report)")
        #expect(report["orders"] == "first,second,third,last", "the order the keys were handled in: \(report)")
    }

    @Test func whatHappensBehindAKeyThatNeverComesDependsOnTheNextKey() throws {
        let report = try ControllerOffMainChild.run("tap-order-refused")
        let typed = ["letter", "space"], waiting = ["escape", "backspace", "down"], shortcuts = ["controlV", "option1"]
        for first in ["plain", "shift"] {
            for next in typed {
                #expect(report["\(first).\(next)"] == "not asked, goes on", "\(first), then \(next): it follows: \(report)")
                #expect(try number("\(first).\(next).shortest", in: report) < 0.05, "\(first), then \(next): it waited: \(report)")
            }
            for next in waiting + shortcuts {
                let shortest = try number("\(first).\(next).shortest", in: report)
                #expect(shortest >= Self.limit && shortest <= 0.3, "\(first), then \(next): \(shortest) s: \(report)")
                let end = waiting.contains(next) ? "not asked, goes on" : "asked, kept"
                #expect(report["\(first).\(next)"] == end, "\(first), then \(next), its time over: \(report)")
            }
        }
        for first in ["command", "control"] {
            for next in typed + waiting + shortcuts {
                #expect(report["\(first).\(next)"] == "asked, kept", "\(first), then \(next): \(report)")
                #expect(try number("\(first).\(next).shortest", in: report) < 0.05, "\(first), then \(next): it waited for a shortcut: \(report)")
            }
        }
    }

    @Test func aWordTypedVeryFastInAPageKeepsItsOrderWhenTheMacHandsTheKeysOverInBatches() throws {
        let report = try ControllerOffMainChild.run("tap-order-word")
        #expect(report["slowly"] == "women|", "the premise (women typed slowly into the panel): \(report)")
        for app in ["quick", "slow"] {
            for pace in [0, 3, 10, 30] {
                #expect(report["\(app).\(pace)"] == "women|", "\(pace) ms between two letters, an app that is \(app): \(report)")
            }
        }
    }

    @Test func aKeyForThePanelInTheSameBatchComesAfterTheWord() throws {
        let report = try ControllerOffMainChild.run("tap-order-word-end")
        for (key, end) in [("backspace", "wome|"), ("return", "|women"), ("escape", "|")] {
            #expect(report["\(key).slowly"] == end, "the premise (women typed slowly, then \(key)): \(report)")
            for way in ["quick.0", "quick.10", "quick.30", "slow.10"] {
                #expect(report["\(key).\(way)"] == end, "\(key) right after women, \(way) ms between two keys: \(report)")
            }
        }
    }

    private func body(of function: String, in text: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let start = try #require(text.range(of: "func \(function)("), "no function \(function)", sourceLocation: sourceLocation)
        return try #require(Source.balanced(in: text, from: start.upperBound), "\(function) has no body", sourceLocation: sourceLocation)
    }

    @Test func aKeyThatComesFromTheAppIsToldToTheKeyGuardBeforeItIsHandled() throws {
        let body = try body(of: "handleKeyDown", in: Source.read("InputController.swift"))
        let telling = #/if !atTap \{\s*handedOver\(event\)\s*\}/#
        let told = try #require(body.firstRange(of: telling), "a key that comes from the app, and only that, is told to the key guard: \(body)")
        let handled = try #require(body.range(of: "answeredOnce("), "copies of a key are dropped in answeredOnce: \(body)")
        #expect(told.upperBound <= handled.lowerBound, "it must be told before it is handled or dropped as a copy: \(body)")
        #expect(!body[..<told.lowerBound].contains("handleNewKeyDown("), "handled before it is told: \(body)")
        let left = body[..<told.lowerBound].split(separator: "\n")
            .filter { $0.contains("return") && !$0.contains("TerminalPaste.isOurs(event)") }
        #expect(left.isEmpty, "only the keys the input method posted itself may leave before it is told: \(left)")
    }

    @Test func everyKeyFromTheAppGoesThatWay() throws {
        let entry = try Source.read("InputController+Recording.swift")
        #expect(entry.contains("handleKeyDown(") && !entry.contains("handleNewKeyDown("), "a key from the app is handled without being told")
        let handling = try Source.allSources().filter { $0.text.contains("handleNewKeyDown(") }.map(\.name)
        #expect(handling == ["InputController+TypeOut.swift", "InputController.swift"],
                "only handleKeyDown, and the keys held back while text was typed out, may be handled there: \(handling)")
    }

    @Test func theKeyGuardHearsWhichKeyHasCome() throws {
        let controller = try body(of: "handedOver", in: Source.read("InputController+KeyTap.swift"))
        #expect(controller.contains("KeyGuard.shared.handedOver(event)"), "\(controller)")
        let keyGuard = try body(of: "handedOver", in: Source.read("KeyGuard.swift"))
        #expect(keyGuard.contains("event.keyCode"), "the key is told by its key code: \(keyGuard)")
    }
}
