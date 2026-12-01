import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Leaving the field while dictation runs (decision D2, 2026-12-01: a key or a click between the voice key's press and
/// its release drops the recording). While the key is held, a click or the focus leaving puts nothing heard in; once it
/// is let go, the transcript on its way is the user's and goes in as before.
@Suite(.serialized)
struct VoiceLeavingTests {
    /// A focused field, voice input on and supported, the right ⌘ held.
    func host() -> FakeHost {
        var services = SessionServices(loadSettings: {
            var config = Config.default
            config.uiLanguage = "en"
            config.voiceInput = true
            return config
        })
        services.levelOne = { .engine(FakeEngine()) }
        services.voiceSupported = { true }
        services.isVoiceKeyHeld = { true }
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    /// Dictation started by the right ⌘ held, "你好" heard so far: its id.
    func listening(_ host: FakeHost) -> Int? {
        host.modifiers(ModifierChange(key: .modifier(.command, .right), modifiers: [.command, .rightCommand], timestamp: 100))
        host.fireTimers()
        guard case let .startVoice(id, _)? = host.platformActions.last else { return nil }
        host.send(.voice(.text("你好", id: id)))
        return id
    }

    @Test(arguments: [SessionEvent.pointerDown, .blur]) func leavingWhileTheKeyIsHeldPutsNothingIn(_ event: SessionEvent) async throws {
        try await Features.$voiceInputInTests.withValue(true) {
            try await withInterfaceLanguage("en") {
                let host = host()
                let id = try #require(listening(host), "no dictation: \(host.platformActions)")
                #expect(host.composer.voice == .listening(id: id, text: "你好"))
                host.send(event)
                #expect(host.composer.voice == .off)
                #expect(host.platformActions.contains(.cancelVoice(id: id)), "\(host.platformActions)")
                #expect(host.document.isEmpty, "nothing heard goes in (\(host.document))")
                // The key's release then, and a late transcript: still nothing.
                host.modifiers(ModifierChange(key: .modifier(.command, .right), modifiers: [], timestamp: 101))
                host.send(.voice(.finished("你好。", id: id)))
                #expect(host.document.isEmpty && host.composer.voice == .off, "\(host.document)")
                #expect(!host.platformActions.contains(.stopVoice(id: id)), "\(host.platformActions)")
            }
        }
    }

    /// Let go first: the transcript on its way is what the user said to put in, and a click then leaves as before.
    @Test func aClickAfterTheReleaseKeepsWhatWasHeard() async throws {
        try await Features.$voiceInputInTests.withValue(true) {
            try await withInterfaceLanguage("en") {
                let host = host()
                let id = try #require(listening(host), "no dictation: \(host.platformActions)")
                host.modifiers(ModifierChange(key: .modifier(.command, .right), modifiers: [], timestamp: 101))
                #expect(host.composer.voice == .finishing(id: id, text: "你好"))
                host.send(.pointerDown)
                #expect(host.document == "你好", "\(host.document)")
            }
        }
    }
}
