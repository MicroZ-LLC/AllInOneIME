import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the candidate panel while voice input runs (hold fn to talk, 0.7.7), written from
// the specification only:
// 1. While it listens, the status line starts with a drawn mark (sound bars) and reads "正在听…" / "Listening…"; no emoji
//    anywhere in the panel's model (not the microphone, not in status, footer, detail, input line or rows).
// 2. After the key is let go and before the final text, the mark is the "recognizing" one and the status reads
//    "识别中…" / "Recognizing…".
// 3. The words heard so far show exactly once, in the input line on top; the status never holds them, in either state,
//    however long they are; whenever something was heard, the input line holds it.
// 4. While recognizing, the footer doesn't repeat "识别中…" / "Recognizing…": it tells only how to cancel with Esc; when
//    the action runs after recognition, it still says it sends once recognized and that Esc cancels.
// 5. While listening, the footer is "松开 fn 结束 · Esc 取消" / "Release fn to stop · Esc cancel"; with a command draft and
//    ⏎ the action key, "松开 fn 结束 · ⏎ 直接执行 · Esc 取消" / "Release fn to stop · ⏎ run now · Esc cancel" (⏎ with fn still
//    held stops and runs the command once recognized).
// 6. With voice off (neither listening nor recognizing), the panel's model carries no voice mark.
// 7. The core names the mark by state only (listening / recognizing), never an Apple symbol or image.
// 8. In Windows' terms (its voice key the right Ctrl) the texts still name the right Ctrl.
//
// They drive the session as the Mac shell does (VoiceRig.swift tells how: fn the modifier change of `.function`) and
// read every panel it
// shows (`SessionOutput.panel`), in a Chinese and an English interface. Not reachable here (the shell's): how the mark is
// drawn (the bars, their color and motion), the recognizer and the microphone.

/// A text field with the focus, Chinese and English the input languages, voice input on and supported, the action key
/// ⏎ (so ⏎ with fn held runs a command after recognition), the interface in `ui`'s language.
private final class VoiceMarkRig {
    /// The modifiers held, and the time, as the session reads them from the system.
    final class World: @unchecked Sendable {
        var held: Modifiers = []
        var now: TimeInterval = 100
    }

    let world = World()
    let host: FakeHost

    init(_ ui: VoicePanelMarkAcceptanceTests.UI) {
        var config = Config.default
        config.uiLanguage = ui.rawValue
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        config.voiceInput = true
        config.actionKey = .enter
        let fixed = config, world = world
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(FakeEngine()) }
        services.voiceSupported = { true }
        services.isVoiceKeyHeld = { !world.held.subtracting(.capsLock).isEmpty }
        services.keyPressedWithin = { _ in false }
        services.pointerUsedWithin = { _ in false }
        services.pointerMovedWithin = { _ in false }
        services.uptime = { world.now }
        host = FakeHost(services: services)
        host.focus()
    }

    /// fn goes down: its key `.function`, the modifiers with `.function`.
    func pressFn() {
        world.held.insert(.function)
        host.modifiers(ModifierChange(key: .function, modifiers: world.held, timestamp: world.now))
    }

    /// fn is let go: the same key, the modifiers without `.function`.
    func releaseFn() {
        world.held.remove(.function)
        host.modifiers(ModifierChange(key: .function, modifiers: world.held, timestamp: world.now))
    }

    /// `seconds` go by: the timers due by then fire.
    func wait(_ seconds: TimeInterval) {
        world.now += seconds
        host.fireTimers { (host.timerDelays[$0] ?? 0) <= seconds }
    }

    /// fn held until dictation listens: its id.
    func listen() throws -> Int {
        pressFn()
        wait(1)
        let id = host.platformActions.compactMap { if case let .startVoice(id, _) = $0 { id } else { nil } }.last
        return try #require(id, "no dictation started: \(host.platformActions)")
    }

    /// "@i" Tab: the @improve command's draft, waiting for its text.
    func improveDraft() {
        host.type("@i")
        host.press(FakeHost.tab)
    }

    /// ⏎ with fn still held: the action, run once recognized. No modifier on the key: fn is never on a key's.
    func pressReturn() {
        host.press(FakeHost.enter)
    }

    /// Every panel the session showed since its output `start` (hidden ones left out).
    func panels(since start: Int = 0) -> [PanelModel] {
        host.outputs.dropFirst(start).compactMap { if case let .panel(model?) = $0 { model } else { nil } }
    }

    func shown() throws -> PanelModel { try #require(host.panel, "no panel shown") }
}

@Suite("Voice input: the panel's mark, status and footer")
struct VoicePanelMarkAcceptanceTests {
    /// The interface language, as the settings name it, and what the panel says in it.
    enum UI: String, CaseIterable, Sendable {
        case zh, en

        var listening: String { self == .zh ? "正在听…" : "Listening…" }
        var recognizing: String { self == .zh ? "识别中…" : "Recognizing…" }
        /// What "recognizing" is, without its ellipsis: never in the footer while recognizing.
        var recognizingWord: String { self == .zh ? "识别中" : "recognizing" }
        var escCancels: String { self == .zh ? "Esc 取消" : "Esc cancel" }
        /// The footer while listening (the Mac's key names, the core's everywhere but Windows).
        var listeningFooter: String { self == .zh ? "松开 fn 结束 · Esc 取消" : "Release fn to stop · Esc cancel" }
        /// The footer while listening with a command draft, ⏎ the action key.
        var listeningFooterRunNow: String {
            self == .zh ? "松开 fn 结束 · ⏎ 直接执行 · Esc 取消" : "Release fn to stop · ⏎ run now · Esc cancel"
        }
        /// It sends once recognized.
        var sendsOnceRecognized: [String] { self == .zh ? ["识别完", "发送"] : ["send", "once recognized"] }
    }

    /// What was heard: a few words, and many (the status never holds them, however long).
    enum Heard: String, CaseIterable, Sendable {
        case short, long

        var words: String {
            switch self {
            case .short: "我今天有点不舒服 hello world"
            case .long: String(repeating: "明天的会议改到下午三点 please bring the slides ", count: 25)
            }
        }

        /// Heard a little later: what was heard grows.
        var more: String { words + "还有一件事 one more thing" }
    }

    // MARK: Helpers

    /// Every piece of text stored in `value`, each once (its rows', status's, input's, hints' …), found by walking its
    /// fields as the language reflects them.
    static func strings(in value: Any) -> [String] {
        if let text = value as? String { return [text] }
        return Mirror(reflecting: value).children.flatMap { strings(in: $0.value) }
    }

    /// The model as it is stored, every piece of text in it, one a line.
    static func dumped(_ model: PanelModel) -> String { strings(in: model).joined(separator: "\n") }

    /// An emoji: drawn as a picture by default, a picture's selector, or a pictograph (🎤 U+1F3A4, 🎙 U+1F399 …).
    static func isEmoji(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isEmojiPresentation || scalar.value == 0xFE0F || (0x1F000...0x1FAFF).contains(scalar.value)
    }

    /// Point 1: no emoji anywhere in `model` (its status, footer, detail, input line, rows, every other field).
    static func expectNoEmoji(_ model: PanelModel, _ when: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let text = dumped(model) + [model.inputLine, model.statusText, model.footerHints.note].compactMap { $0 }.joined()
        let emoji = text.unicodeScalars.filter(isEmoji).map { String($0) }
        #expect(emoji.isEmpty, "\(when): \(emoji) in \(model)", sourceLocation: sourceLocation)
    }

    static func occurrences(of needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

    /// Point 3: `words` exactly once in the model, in the input line on top; the status without them, nor their start.
    static func expectHeardOnce(_ words: String, in model: PanelModel, _ when: String,
                                sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(model.inputLine?.contains(words) == true, "\(when): not in the input line: \(model.inputLine ?? "none")",
                sourceLocation: sourceLocation)
        #expect(occurrences(of: words, in: dumped(model)) == 1, "\(when): not once in \(model)", sourceLocation: sourceLocation)
        let status = model.statusText ?? ""
        #expect(!status.contains(words) && !status.contains(String(words.prefix(4))), "\(when): in the status: \(status)",
                sourceLocation: sourceLocation)
    }

    /// Point 4: while recognizing, the footer doesn't say it recognizes, nor does what a shell draws of it.
    static func expectFooterDoesNotRepeatRecognizing(_ model: PanelModel, _ ui: UI,
                                                     sourceLocation: SourceLocation = #_sourceLocation) {
        let drawn = model.footerHints
        let footer = ([model.footer, drawn.note ?? ""] + drawn.hints.map { $0.key + " " + $0.text }).joined(separator: " | ")
        #expect(!footer.lowercased().contains(ui.recognizingWord), "\(footer)", sourceLocation: sourceLocation)
        #expect(model.note == nil || !(model.note ?? "").lowercased().contains(ui.recognizingWord), "\(model.note ?? "")",
                sourceLocation: sourceLocation)
    }

    // MARK: 1, 5 — listening

    @Test(arguments: UI.allCases)
    func whileListeningTheStatusIsTheListeningMarkAndListeningAndTheFooterSaysHowToStopAndCancel(_ ui: UI) throws {
        let rig = VoiceMarkRig(ui)
        let id = try rig.listen()
        for heard in ["", Heard.short.words] {
            if !heard.isEmpty { rig.host.send(.voice(.text(heard, id: id))) }
            let model = try rig.shown()
            // The checks below see what they check: the status's text among the model's, the microphones as emoji, the
            // key symbols not.
            #expect(Self.strings(in: model).contains(ui.listening) && Self.strings(in: model).contains(model.footer))
            #expect("🎤🎙️".unicodeScalars.allSatisfy(Self.isEmoji))
            #expect(!"⌘⏎⌫⇧⌥→←↑↓▏…·".unicodeScalars.contains(where: Self.isEmoji))
            #expect(model.statusIcon == .listening, "heard \"\(heard)\": \(model)")
            #expect(model.statusText == ui.listening, "heard \"\(heard)\": \(model.status)")
            #expect(model.footer == ui.listeningFooter, "heard \"\(heard)\": \(model.footer)")
        }
        for model in rig.panels() { Self.expectNoEmoji(model, "listening") }
    }

    // MARK: 2, 4 — recognizing

    @Test(arguments: UI.allCases)
    func afterLettingGoTheStatusIsTheRecognizingMarkAndTheFooterOnlySaysEscCancels(_ ui: UI) throws {
        let rig = VoiceMarkRig(ui)
        let id = try rig.listen()
        rig.host.send(.voice(.text(Heard.short.words, id: id)))
        rig.wait(0.5)
        let start = rig.host.outputs.count
        rig.releaseFn()
        #expect(rig.host.composer.voice == .finishing(id: id, text: Heard.short.words), "\(rig.host.composer.voice)")
        let model = try rig.shown()
        #expect(model.statusIcon == .recognizing, "\(model)")
        #expect(model.statusText == ui.recognizing, "\(model.status)")
        Self.expectFooterDoesNotRepeatRecognizing(model, ui)
        // Only how to cancel with Esc.
        #expect(model.footer.contains(ui.escCancels), "\(model.footer)")
        #expect(model.footer.components(separatedBy: " · ").count == 1, "more than Esc: \(model.footer)")
        #expect(model.footerHints.hints.map(\.key) == ["Esc"], "\(model.footerHints)")
        for model in rig.panels(since: start) {
            #expect(model.statusIcon == .recognizing && model.statusText == ui.recognizing, "\(model)")
            Self.expectNoEmoji(model, "recognizing")
        }
    }

    @Test(arguments: UI.allCases)
    func lettingGoBeforeAnythingWasHeardStillShowsRecognizing(_ ui: UI) throws {
        let rig = VoiceMarkRig(ui)
        _ = try rig.listen()
        rig.releaseFn()
        let model = try rig.shown()
        #expect(model.statusIcon == .recognizing && model.statusText == ui.recognizing, "\(model)")
        Self.expectFooterDoesNotRepeatRecognizing(model, ui)
        #expect(model.footer.contains(ui.escCancels), "\(model.footer)")
        Self.expectNoEmoji(model, "recognizing, nothing heard")
    }

    // MARK: 3 — the heard words once, in the input line

    @Test(arguments: UI.allCases, Heard.allCases)
    func theWordsHeardShowOnceInTheInputLineWhileListeningAndRecognizing(_ ui: UI, _ heard: Heard) throws {
        let rig = VoiceMarkRig(ui)
        let id = try rig.listen()
        rig.host.send(.voice(.text(heard.words, id: id)))
        Self.expectHeardOnce(heard.words, in: try rig.shown(), "listening")
        rig.host.send(.voice(.text(heard.more, id: id)))
        Self.expectHeardOnce(heard.more, in: try rig.shown(), "listening, heard more")
        rig.wait(0.5)
        rig.releaseFn()
        Self.expectHeardOnce(heard.more, in: try rig.shown(), "recognizing")
        // The recognizer still refines it before the final text: the input line follows, once.
        let refined = heard.more + " 最后"
        rig.host.send(.voice(.text(refined, id: id)))
        Self.expectHeardOnce(refined, in: try rig.shown(), "recognizing, refined")
        for model in rig.panels() {
            #expect(!(model.statusText ?? "").contains(String(heard.words.prefix(4))), "\(model.status)")
            Self.expectNoEmoji(model, "\(heard) words heard")
        }
    }

    // MARK: 3, 4, 5 — after a command, the action run once recognized

    @Test(arguments: UI.allCases)
    func afterACommandTheWordsShowOnceAndTheFooterSaysItSendsOnceRecognizedAndEscCancels(_ ui: UI) throws {
        let rig = VoiceMarkRig(ui)
        rig.improveDraft()
        #expect(rig.host.composer.draftCommand != nil, "no command draft: \(rig.host.composer.draft)")
        let id = try rig.listen()
        rig.host.send(.voice(.text(Heard.short.words, id: id)))
        let listening = try rig.shown()
        #expect(listening.statusIcon == .listening && listening.statusText == ui.listening, "\(listening)")
        Self.expectHeardOnce(Heard.short.words, in: listening, "listening after a command")
        #expect(listening.footer == ui.listeningFooterRunNow, "\(listening.footer)")
        rig.pressReturn()
        #expect(rig.host.composer.actsAfterVoice, "⏎ didn't set the command to run once recognized")
        let recognizing = try rig.shown()
        #expect(recognizing.statusIcon == .recognizing && recognizing.statusText == ui.recognizing, "\(recognizing)")
        Self.expectHeardOnce(Heard.short.words, in: recognizing, "recognizing after a command")
        Self.expectFooterDoesNotRepeatRecognizing(recognizing, ui)
        let footer = recognizing.footer.lowercased()
        for words in ui.sendsOnceRecognized + [ui.escCancels] {
            #expect(footer.contains(words.lowercased()), "\(recognizing.footer)")
        }
        for model in rig.panels() { Self.expectNoEmoji(model, "after a command") }
        // Esc cancels, as the footer says: the mark goes with it.
        rig.host.press(FakeHost.escape)
        #expect(rig.host.composer.voice == .off, "\(rig.host.composer.voice)")
        #expect(rig.host.panel?.statusIcon == nil, "\(rig.host.panel.map { "\($0)" } ?? "")")
    }

    // MARK: 6 — voice off, no mark

    /// How voice is off.
    enum Off: String, CaseIterable, Sendable {
        /// Pinyin typed, no voice key yet.
        case typingPinyin
        /// fn tapped, too short to dictate.
        case quickTap
        /// The final text in.
        case finalText
        /// The final text in after a command's name: the draft goes on, the panel still up.
        case finalTextAfterACommand
        /// Esc while recognizing.
        case escapeWhileRecognizing
        /// Esc while fn is still held, then let go.
        case escapeWhileListening
        /// A click while listening drops the recording.
        case clickWhileListening
    }

    @Test(arguments: UI.allCases, Off.allCases)
    func withVoiceOffThePanelCarriesNoMark(_ ui: UI, _ off: Off) throws {
        let rig = VoiceMarkRig(ui)
        var start = 0
        switch off {
        case .typingPinyin:
            rig.host.type("nihao")
            #expect(rig.host.panel != nil, "no panel for the pinyin")
        case .quickTap:
            rig.pressFn()
            rig.wait(0.05)
            rig.releaseFn()
            rig.wait(1)
        case .finalText, .finalTextAfterACommand:
            if off == .finalTextAfterACommand { rig.improveDraft() }
            let id = try rig.listen()
            rig.host.send(.voice(.text(Heard.short.words, id: id)))
            rig.releaseFn()
            start = rig.host.outputs.count
            rig.host.send(.voice(.finished(Heard.short.words, id: id)))
            if off == .finalTextAfterACommand {
                #expect(rig.host.panel != nil, "the command's panel went away")
            }
        case .escapeWhileRecognizing:
            let id = try rig.listen()
            rig.host.send(.voice(.text(Heard.short.words, id: id)))
            rig.releaseFn()
            start = rig.host.outputs.count
            rig.host.press(FakeHost.escape)
        case .escapeWhileListening:
            let id = try rig.listen()
            rig.host.send(.voice(.text(Heard.short.words, id: id)))
            rig.host.press(FakeHost.escape)  // no modifier: fn is never on a key's
            start = rig.host.outputs.count  // off at the Esc, or at the latest once the key is let go
            rig.releaseFn()
        case .clickWhileListening:
            let id = try rig.listen()
            rig.host.send(.voice(.text(Heard.short.words, id: id)))
            start = rig.host.outputs.count
            rig.host.send(.pointerDown)
        }
        rig.wait(1)
        #expect(rig.host.composer.voice == .off, "\(off): voice still \(rig.host.composer.voice)")
        #expect(rig.host.panel?.statusIcon == nil, "\(off): \(rig.host.panel.map { "\($0)" } ?? "")")
        // Every panel shown since voice went off (with pinyin or a tap: since the focus): none with the mark.
        for model in rig.panels(since: start) { #expect(model.statusIcon == nil, "\(off): \(model)") }
    }

    // MARK: 7 — named by state only

    @Test func theMarkIsNamedByStateOnly() throws {
        #expect(PanelModel.StatusIcon.allCases.map(\.rawValue) == ["listening", "recognizing"])
        #expect(PanelModel.StatusIcon.allCases.map { String(describing: $0) } == ["listening", "recognizing"])
        let rig = VoiceMarkRig(.en)
        let id = try rig.listen()
        rig.host.send(.voice(.text(Heard.short.words, id: id)))
        let listening = try rig.shown()
        rig.releaseFn()
        let recognizing = try rig.shown()
        #expect(listening.statusIcon?.rawValue == "listening" && recognizing.statusIcon?.rawValue == "recognizing")
        // No Apple symbol's or image's name anywhere in the models shown.
        let apple = ["waveform", "mic.", "speaker.wave", "systemname", "systemimage", "symbolname", "sfsymbol", "nsimage",
                     "uiimage"]
        for model in rig.panels() {
            let text = Self.dumped(model).lowercased()
            #expect(!apple.contains { text.contains($0) }, "\(apple.filter { text.contains($0) }) in \(model)")
        }
    }
}

// MARK: - 8 — Windows' terms still name the right Ctrl

extension VoicePanelMarkAcceptanceTests {
    /// The composer with Windows' roles (the right Ctrl held dictates) and the panel drawn in Windows' terms: the tap's
    /// notice and the listening footer name the right Ctrl, as before.
    @Test(arguments: UI.allCases)
    func inWindowsTermsTheTextsStillNameTheRightCtrl(_ ui: UI) {
        let language = ui == .zh ? "zh-Hans" : "en"
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        (composer.modifierRoles, composer.messages) = (.windows, .make(language: language, terms: .windows))
        let ctrl = Key.modifier(.control, .right)
        _ = composer.handleFlagsChanged(key: ctrl, modifiers: [.control, .rightControl], timestamp: 1)
        let tap = composer.handleFlagsChanged(key: ctrl, modifiers: [], timestamp: 1.1)
        let notice = ui == .zh ? "按住右 Ctrl 说话" : "Hold right Ctrl to talk"
        #expect(tap.contains(.notice(notice)), "\(tap)")
        _ = composer.handleFlagsChanged(key: ctrl, modifiers: [.control, .rightControl], timestamp: 2)
        _ = composer.voiceHoldElapsed()
        #expect(composer.voice != .off, "the right Ctrl held didn't dictate")
        let footer = PanelPresenter(config: .default, language: language, terms: .windows).model(for: composer).footer
        #expect(footer == (ui == .zh ? "松开右 Ctrl 结束 · Esc 取消" : "Release right Ctrl to stop · Esc cancel"), "\(footer)")
    }
}
