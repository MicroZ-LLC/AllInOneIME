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

    /// Text put in while the read again is on its way (`typedFirst`: before it is asked, else while it is) is held too:
    /// the language goes to the conversation the answer names, never to the one left.
    @Test(arguments: [false, true]) func textPutInWhileTheConversationIsReadAgainIsTheNewOnes(_ typedFirst: Bool) async throws {
        try await withInterfaceLanguage("en") {
            let learned = rig.newLearned()
            let old = try #require(rig.key("general - Acme")), new = try #require(rig.key("random - Acme"))
            learned.conversationTyped(old, in: .chinese)
            let host = rig.host(learned: learned)
            rig.answer(host)
            #expect(host.composer.inputLanguage == .chinese, "the old conversation's")
            host.send(.pointerDown)
            rig.tapShift(host)
            if typedFirst { host.type("ok ") }
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            if !typedFirst { host.type("ok ") }
            #expect(learned.conversationLanguage(old) == .chinese, "held while the read is on its way")
            rig.answer(host, title: "random - Acme", before: "ok ")
            #expect(host.composer.inputLanguage == .english)
            #expect(learned.conversationLanguage(new) == .english)
            #expect(learned.conversationLanguage(old) == .chinese, "not the conversation left")
            // Once answered, text put in is remembered at once again.
            host.type("thanks ")
            #expect(!host.session.autoLanguage.held)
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
