import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct AutocompleteChatReaderAcceptanceTests {
    static let whole = "Example 0|Example 1|Example 2|Example 3"

    func value(_ name: String) throws -> String {
        let report = try AutocompleteChatReaderChild.report.get()
        return try #require(report[name], "the child told no \(name): \(report)")
    }

    @Test func p27_theMacsReaderGivesTheMessagesWhenNothingIsAgainstIt() throws {
        #expect(try value("whole") == Self.whole)
        #expect(try value("during.nothing") == Self.whole)
        for app in ["com.hnc.Discord", "net.whatsapp.WhatsApp", "com.apple.MobileSMS"] { #expect(try value("reads.\(app)") == "true", "\(app)") }
    }

    @Test(arguments: ["own", "own.settings", "teams", "lark", "lark.electron", "lark.bytedance", "feishu", "wakes"])
    func p27_ourOwnWindowsTeamsAndLarkAreNeverRead(app: String) throws {
        #expect(try value(app) == "no reader")
        #expect(try value("\(app).asked") == "0")
    }

    @Test func p27_noAppNoReader() throws { #expect(try value("none") == "true") }

    @Test(arguments: ["untrusted", "secureInput", "stopped", "noProcess", "ownProcess"])
    func p27_eachReasonAtTheStartGivesNothingAndAsksTheAppNothing(reason: String) throws {
        #expect(try value(reason) == "")
        #expect(try value("\(reason).calls") == "0")
    }

    @Test(arguments: ["during.untrusted", "during.secureInput", "during.focusMoves", "during.focusGone", "during.button", "during.key",
                      "stoppedDuring", "noFocus"])
    func p27_eachReasonThatComesDuringTheReadGivesNothing(reason: String) throws {
        #expect(try value(reason) == "")
        let calls = try value("\(reason).calls")
        #expect(calls != "0", "premise: nothing was read")
    }

    @Test(arguments: ["during.wheel", "during.move"])
    func p27_aScrollOrAMoveOfThePointerDoesNotRefuseTheRead(kind: String) throws {
        #expect(try value(kind) == Self.whole)
    }

    @Test(arguments: ["waiting.button", "waiting.key"])
    func p19_aClickOrAKeyAfterTheSuggestionWasAskedForGivesNothingEvenBeforeTheReadStarts(use: String) throws {
        #expect(try value(use) == "")
        #expect(try value("\(use).calls") == "0")
    }

    @Test func p19_aClickOrAKeyBeforeTheSuggestionWasAskedForDoesNotCount() throws {
        #expect(try value("before.asked") == Self.whole)
    }

    @Test func p19_buttonsAndKeysAreAskedForSinceTheSuggestionWasAskedFor() throws {
        #expect(try value("since.within") == "0.1|0.1")
        let kinds = try value("whole.kinds")
        #expect(kinds.contains("button") && kinds.contains("key") && !kinds.contains("wheel") && !kinds.contains("move"), "\(kinds)")
    }

    @Test func r4_theReadKeepsToItsTimes() throws {
        let longest = try #require(try Double(value("whole.longestCall")))
        #expect(longest > 0 && longest <= 0.0501)
        #expect(try value("whole.looks") == "0.24,0.05|0.24,0.05")
        #expect(try value("lateLook.inTime").hasSuffix("Example 3"))
        #expect(try value("lateLook.tooLate") == "")
    }

    @Test func p26_howeverSlowTheAppIsOnlyWholeNewestMessagesComeInTime() throws {
        #expect(try value("slow.wrong") == "")
        let partly = try value("slow.partly")
        #expect(partly != "0", "premise: no speed cut the read short")
    }

    @Test func r5_stoppedBeforeItStartsTheReadDoesNotEvenLookForTheApp() throws {
        #expect(try value("stopped.lookups") == "0")
        #expect(try value("whole.lookups") == "1")
    }

    @Test func r5_onceStoppedTheReadAsksNoMoreWhereverItIs() throws {
        #expect(try value("stoppedAnywhere") == "")
    }

    @Test func p27_theReadChangesNothingInTheApp() throws {
        #expect(try value("whole.changes") == "0")
        for file in ["Sources/AllInOneIME/RecentMessagesReader.swift", "Sources/AllInOneIME/AXTree.swift",
                     "Sources/AllInOneIMEMac/RecentMessages.swift", "Sources/AllInOneIMEMac/ConversationWalk.swift"] {
            let code = try AuditCSource.code(file)
            for word in ["SetAttributeValue", "PerformAction", "PostKeyboardEvent", "PageContextReader.wake", "AXManualAccessibility",
                         "AXEnhancedUserInterface", "CGEventPost", ".post("] {
                #expect(!code.contains(word), "\(file): \(word)")
            }
        }
    }

    @Test func p19_theSessionTakesTheMacsReaderAndTheSameRecordOfButtonsAndKeys() throws {
        let services = try AuditCSource.code("Sources/AllInOneIME/SessionServices+Mac.swift")
        #expect(services.contains("services.recentMessages = { RecentMessagesReader.reader(for: $0) }"))
        #expect(services.contains("services.keyPressedWithin = { RecentInput.shared.used([.key], within: $0) }"))
        #expect(services.contains("services.pointerUsedWithin = { RecentInput.shared.used([.button, .wheel], within: $0) }"))
    }
}
