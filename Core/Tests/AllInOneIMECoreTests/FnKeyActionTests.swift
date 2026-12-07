import Foundation
import Testing
@testable import AllInOneIMECore

/// What macOS itself does on fn, voice input's key on the Mac (`FnKeyAction`): read from its setting, and where it acts,
/// what the voice setting's note and the doctor tell the user to change.
struct FnKeyActionTests {
    let en = InterfaceWords(language: "en"), zh = InterfaceWords(language: "zh-Hans")

    @Test func theSettingsValuesAreItsActions() {
        #expect(FnKeyAction(usageType: 0) == .nothing && FnKeyAction(usageType: 1) == .changeInputSource)
        #expect(FnKeyAction(usageType: 2) == .emojiAndSymbols && FnKeyAction(usageType: 3) == .dictation)
        #expect(FnKeyAction(usageType: nil) == .systemDefault && FnKeyAction(usageType: 9) == .other(9))
    }

    @Test func whereMacOSActsTheAdviceSaysWhatToChange() throws {
        #expect(FnKeyAction.nothing.voiceAdvice(in: en) == nil && FnKeyAction.nothing.voiceAdvice(in: zh) == nil)
        let named = try #require(FnKeyAction.changeInputSource.voiceAdvice(in: en))
        #expect(named.contains("“Change Input Source”") && named.contains("System Settings → Keyboard") && named.contains("“Do Nothing”"))
        let chinese = try #require(FnKeyAction.emojiAndSymbols.voiceAdvice(in: zh))
        #expect(chinese.contains("「显示表情与符号」") && chinese.contains("「不执行任何操作」"))
        #expect(FnKeyAction.dictation.voiceAdvice(in: en)?.contains("“Start Dictation”") == true)
        // Never chosen, or a value this version doesn't know: the advice without a name.
        for action in [FnKeyAction.systemDefault, .other(9)] {
            let advice = try #require(action.voiceAdvice(in: en))
            #expect(advice.hasPrefix("macOS also acts when fn is pressed") && advice.contains("“Do Nothing”"))
        }
    }

    /// The doctor, with voice input on: a warning where macOS acts on fn too (what to change in its detail), a tick where it
    /// does nothing; nothing with voice input off or where the shell didn't look.
    @Test func theDoctorSaysSoWithVoiceInputOn() {
        func findings(voice: Bool, _ fnKey: FnKeyAction?) -> [Doctor.Finding] {
            var facts = Doctor.Facts()
            var config = Config.default
            config.voiceInput = voice
            facts.config = config
            facts.fnKey = fnKey
            return Doctor.findings(facts, chinese: false).filter { $0.title.hasPrefix("Hold fn to talk") }
        }
        let acting = findings(voice: true, .changeInputSource)
        #expect(acting.map(\.status) == [.warning] && acting.first?.area == .inputMethod)
        #expect(acting.first?.detail == FnKeyAction.changeInputSource.voiceAdvice(in: en))
        #expect(findings(voice: true, .nothing).map(\.status) == [.ok])
        #expect(findings(voice: false, .changeInputSource).isEmpty && findings(voice: true, nil).isEmpty)
    }
}
