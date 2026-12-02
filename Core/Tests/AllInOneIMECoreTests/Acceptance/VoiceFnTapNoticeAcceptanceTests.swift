import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for when a quick tap of fn says "按住 fn 说话" / "Hold fn to talk" (B1; the owner,
// 2026-12-01), written from the specification only (the rig: VoiceRig.swift):
// B1.1 The shell tells what macOS does on fn through `SessionServices.fnKeyAction: () -> FnKeyAction?`, nil by default,
//      read at the moment of the tap.
// B1.2 A quick tap of fn (under 0.45 s, nothing else meanwhile) says it only where that reads `.nothing`. Reading
//      `.changeInputSource`, `.emojiAndSymbols`, `.dictation`, `.systemDefault`, `.other(n)` or nil: no notice, and no
//      panel says it either; nothing is recorded either way.
// B1.3 S2's tap that says it (VoiceFnAcceptanceTests.swift) needs the rig's `fnKeyAction = { .nothing }`, as VoiceRig
//      has it unless a test says otherwise.
// B1.4 On Windows (the `.windows` roles) a quick tap of the right Ctrl still says how to talk, no fact needed.

@Suite("Voice input: a tap of fn says how to talk only where macOS does nothing on fn")
struct VoiceFnTapNoticeAcceptanceTests {
    // MARK: B1.1 — the shell's fact: nil by default, read at the tap

    @Test func theFactIsNilUnlessTheShellTellsIt() {
        let services = SessionServices(loadSettings: { .default })
        #expect(services.fnKeyAction() == nil)
    }

    /// What it reads when fn goes down doesn't count: what it reads when fn comes up does.
    @Test(arguments: ["zh", "en"], VoiceRig.FnFact.allCases.filter { $0 != .nothing })
    func theFactIsReadAtTheTap(_ ui: String, _ other: VoiceRig.FnFact) throws {
        let said = try #require(VoiceRig.holdToTalk[ui])
        // Changed to "Do Nothing" while fn was down: it says how to talk.
        let toNothing = VoiceRig(ui: ui)
        toNothing.world.fnKeyAction = other.value
        var start = toNothing.host.outputs.count
        toNothing.pressFn()
        toNothing.wait(0.1)
        toNothing.world.fnKeyAction = .nothing
        toNothing.releaseFn()
        #expect(toNothing.notices(since: start).contains(said), "\(other) → nothing: \(toNothing.notices(since: start))")
        // Changed from "Do Nothing" while fn was down: it says nothing.
        let fromNothing = VoiceRig(ui: ui)
        start = fromNothing.host.outputs.count
        fromNothing.pressFn()
        fromNothing.wait(0.1)
        fromNothing.world.fnKeyAction = other.value
        fromNothing.releaseFn()
        fromNothing.wait(1)
        #expect(fromNothing.notices(since: start).isEmpty, "nothing → \(other): \(fromNothing.notices(since: start))")
    }

    // MARK: B1.2, B1.3 — the notice only with `.nothing`, also in a panel

    /// A tap: in either interface language, just under the hold's 0.45 s with nothing typed, or a moment with pinyin
    /// typed (the candidate panel up, where the notice would show in it).
    struct Tap: Sendable, CustomStringConvertible {
        var ui: String
        var pinyinTyped: Bool
        var seconds: TimeInterval

        static let all = ["zh", "en"].flatMap { ui in [Tap(ui: ui, pinyinTyped: false, seconds: 0.4), Tap(ui: ui, pinyinTyped: true, seconds: 0.1)] }

        var description: String { "\(ui), \(pinyinTyped ? "pinyin typed" : "nothing typed"), \(seconds) s" }
    }

    @Test(arguments: VoiceRig.FnFact.allCases, Tap.all)
    func aQuickTapSaysHoldFnToTalkOnlyWhereMacOSDoesNothingOnFn(_ fact: VoiceRig.FnFact, _ tap: Tap) throws {
        let rig = VoiceRig(ui: tap.ui)
        rig.world.fnKeyAction = fact.value
        if tap.pinyinTyped {
            rig.host.type("ni")
            #expect(rig.host.panel != nil, "no panel for the pinyin")
        }
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(tap.seconds)
        rig.releaseFn()
        let said = try #require(VoiceRig.holdToTalk[tap.ui])
        if fact == .nothing {
            #expect(rig.notices(since: start).contains(said), "\(tap): \(rig.notices(since: start))")
        } else {
            #expect(rig.notices(since: start).isEmpty, "\(fact), \(tap): \(rig.notices(since: start))")
            #expect(!rig.said(VoiceRig.holdToTalk["zh"] ?? "", since: start) && !rig.said(VoiceRig.holdToTalk["en"] ?? "", since: start))
        }
        rig.wait(1)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off, "\(fact), \(tap): \(rig.host.platformActions)")
    }

    // MARK: B1.4 — Windows: a tap of the right Ctrl still says how to talk

    /// Whatever fact a shell may hand over (`.none`: none handed over, the composer's default).
    @Test(arguments: ["zh-Hans", "en"], VoiceRig.FnFact.allCases)
    func onWindowsATapOfTheRightCtrlStillSaysHowToTalk(_ language: String, _ fact: VoiceRig.FnFact) {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        (composer.modifierRoles, composer.messages) = (.windows, .make(language: language, terms: .windows))
        if fact != .none { composer.fnKeyAction = { fact.value } }
        let ctrl = Key.modifier(.control, .right)
        _ = composer.handleFlagsChanged(key: ctrl, modifiers: [.control, .rightControl], timestamp: 1)
        let tap = composer.handleFlagsChanged(key: ctrl, modifiers: [], timestamp: 1.1)
        let notice = language == "en" ? "Hold right Ctrl to talk" : "按住右 Ctrl 说话"
        #expect(tap.contains(.notice(notice)), "\(fact): \(tap)")
        #expect(composer.voice == .off)
    }
}
