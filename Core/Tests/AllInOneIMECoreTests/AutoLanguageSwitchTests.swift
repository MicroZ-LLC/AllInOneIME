import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// The user's switch while a read again is on its way (`InputSession+AutoLanguage.swift`): ⌥↓ or a click to another
/// channel in Slack, then Shift within the second before the read answers. The answer neither undoes the switch nor
/// files it under the channel left.
@Suite(.serialized)
struct AutoLanguageSwitchTests {
    let rig = AutoLanguageSessionTests()

    /// `beforeTheRead`: Shift between the click and the read being asked (the delay), else while it is asked.
    @Test(arguments: [false, true]) func aSwitchWhileTheConversationIsReadAgainIsTheNewOnes(_ beforeTheRead: Bool) async throws {
        try await withInterfaceLanguage("en") {
            let learned = rig.newLearned()
            learned.conversationTyped(try #require(rig.key("english-team - Acme")), in: .english)
            let host = rig.host(learned: learned)
            rig.answer(host, before: "Thanks, see you at the standup tomorrow")
            #expect(host.composer.inputLanguage == .english, "chosen automatically")
            host.send(.pointerDown)
            if beforeTheRead { rig.tapShift(host) }
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            #expect(host.conversationReads.count == 2, "read again after the click")
            if !beforeTheRead { rig.tapShift(host) }
            #expect(host.composer.inputLanguage == .chinese, "the user's switch")
            // The answer: another conversation, the field empty. The user's switch stands, and is that one's.
            rig.answer(host, title: "english-team - Acme", before: "")
            #expect(host.composer.inputLanguage == .chinese)
            #expect(host.session.autoLanguage.userSwitched)
            #expect(learned.conversationLanguage(rig.key("english-team - Acme")) == .chinese)
            #expect(learned.conversationLanguage(rig.key("general - Acme")) == nil, "not the conversation left")
        }
    }

    /// The same conversation after all: the switch is remembered for it, once the answer says so.
    @Test func aSwitchWhileTheSameConversationIsReadAgainIsItsOwn() async throws {
        await withInterfaceLanguage("en") {
            let learned = rig.newLearned()
            let host = rig.host(learned: learned)
            rig.answer(host)
            host.send(.pointerDown)
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            rig.tapShift(host)
            #expect(learned.conversationLanguage(rig.key("general - Acme")) == nil, "not yet: the answer tells which")
            rig.answer(host)
            #expect(host.composer.inputLanguage == .english)
            #expect(learned.conversationLanguage(rig.key("general - Acme")) == .english)
        }
    }

    /// Without a read on its way, the switch is kept at once, as before.
    @Test func aSwitchWithNoReadOnItsWayIsKeptAtOnce() async {
        await withInterfaceLanguage("en") {
            let learned = rig.newLearned()
            let host = rig.host(learned: learned)
            rig.answer(host)
            rig.tapShift(host)
            #expect(learned.conversationLanguage(rig.key("general - Acme")) == .english)
        }
    }
}
