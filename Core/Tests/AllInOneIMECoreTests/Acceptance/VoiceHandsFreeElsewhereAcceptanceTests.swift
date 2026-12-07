import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for hands-free voice input (fn ⌃; the owner, 2026-12-01) where voice is off, on Windows,
// and in the settings, written from the specification only (the gesture itself: VoiceHandsFreeAcceptanceTests.swift;
// the rig: VoiceRig.swift):
// A14. With the voice setting off, or `voiceSupported` false: the gesture starts nothing, says nothing, shows no panel.
// A15. Windows has no pair (`ModifierRoles.windows.voiceToggle == nil`); its right Ctrl held still dictates as before.
// A16. The voice setting's text tells both gestures (fn held; fn and ⌃ together), and has the sentence that another app
//      (WeChat) may listen for fn too.

@Suite("Voice input hands-free: voice off, Windows, the settings")
struct VoiceHandsFreeElsewhereAcceptanceTests {
    // MARK: A14 — voice off or not supported: the gesture does nothing

    enum Unavailable: String, CaseIterable, Sendable {
        case settingOff, notSupported

        var rig: VoiceRig { self == .settingOff ? VoiceRig(voiceInput: false) : VoiceRig(voiceSupported: false) }
    }

    /// The gesture tapped twice (a start, then a stop if it had started), briefly or held a while.
    @Test(arguments: Unavailable.allCases, VoiceRig.Pair.all)
    func withVoiceOffOrUnsupportedTheGestureDoesNothing(_ unavailable: Unavailable, _ pair: VoiceRig.Pair) {
        let rig = unavailable.rig
        let start = rig.host.outputs.count
        rig.tapPair(pair)
        rig.wait(1)
        rig.tapPair(pair, holding: 2)
        rig.wait(1)
        #expect(!rig.dictationStarted && !rig.dictationEnded, "\(unavailable), \(pair): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree)
        #expect(rig.noticesAlone(since: start).isEmpty, "\(unavailable): \(rig.noticesAlone(since: start))")
        #expect(rig.panels(since: start).isEmpty && rig.host.panel == nil, "\(unavailable): \(rig.panels(since: start))")
    }

    // MARK: A15 — Windows: no pair, the right Ctrl held as before

    @Test func windowsHasNoHandsFreePairAndTheMacsIsControl() {
        #expect(ModifierRoles.windows.voiceToggle == nil)
        #expect(ModifierRoles.mac.voiceToggle == .control)
    }

    /// The composer in Windows' terms (its voice key the right Ctrl): held, it dictates, let go, it stops; it never
    /// listens hands-free.
    @Test func onWindowsTheRightCtrlHeldStillDictatesAsBefore() {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        (composer.modifierRoles, composer.messages) = (.windows, .make(language: "en", terms: .windows))
        let ctrl = Key.modifier(.control, .right)
        let down = composer.handleFlagsChanged(key: ctrl, modifiers: [.control, .rightControl], timestamp: 1)
        #expect(down.contains(.armVoice(delay: Composer.voiceArmDelay)), "\(down)")
        let started = composer.voiceHoldElapsed()
        #expect(started.contains { if case .startVoice = $0 { true } else { false } }, "\(started)")
        #expect(composer.voice != .off && !composer.listensHandsFree, "\(composer.voice)")
        let up = composer.handleFlagsChanged(key: ctrl, modifiers: [], timestamp: 2)
        #expect(up.contains { if case .stopVoice = $0 { true } else { false } }, "\(up)")
        #expect(!up.contains { if case .cancelVoice = $0 { true } else { false } }, "\(up)")
    }

    /// Both Ctrls tapped together on Windows (the nearest to a pair there): nothing starts.
    @Test func onWindowsBothCtrlsTappedTogetherStartNothing() {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        (composer.modifierRoles, composer.messages) = (.windows, .make(language: "en", terms: .windows))
        var effects: [Composer.Effect] = []
        effects += composer.handleFlagsChanged(key: .modifier(.control, .right), modifiers: [.control, .rightControl], timestamp: 1)
        effects += composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: [.control, .rightControl, .leftControl],
                                               timestamp: 1.05)
        effects += composer.handleFlagsChanged(key: .modifier(.control, .right), modifiers: [.control, .leftControl], timestamp: 1.2)
        effects += composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: [], timestamp: 1.25)
        #expect(!effects.contains { if case .startVoice = $0 { true } else { false } }, "\(effects)")
        #expect(composer.voice == .off && !composer.listensHandsFree)
    }

    // MARK: A16 — the voice setting's text

    @Test(arguments: ["zh-Hans", "en"])
    func theVoiceSettingTellsBothGesturesAndThatAnotherAppMayListenForFn(_ language: String) {
        let (label, help) = UIText.$scopedLanguage.withValue(language) { (UIText.voiceInputLabel, UIText.voiceInputHelp) }
        let lines = (label + "\n" + help).components(separatedBy: "\n")
        let zh = language != "en"
        // Holding fn.
        #expect(lines.contains { $0.contains(zh ? "按住 fn" : "Hold fn") }, "\(lines)")
        // fn and ⌃ together, hands-free.
        #expect(lines.contains { $0.contains("fn") && $0.contains("⌃") }, "\(lines)")
        // Another app (WeChat) listening for fn too.
        #expect(lines.contains { line in
            line.contains("fn") && line.contains(zh ? "微信" : "WeChat") && line.lowercased().contains(zh ? "app" : "other app")
        }, "\(lines)")
    }
}
