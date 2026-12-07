import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Hands-free dictation on the Mac (the owner, 2026-12-01): fn and ⌃ tapped together start it at once and the same tap
/// stops it (Composer+VoicePair.swift); a third key, another modifier, a click or the pointer moved make the chord
/// someone else's; ⌃ joining fn held alone before the hold starts makes it the pair's, after it changes nothing. While it
/// records: Esc cancels, the action key runs a command once recognized, fn alone does nothing, a click or leaving the
/// field drops it, any other key puts in what was heard so far first. Its footer.
@Suite(.serialized)
struct VoicePairTests {
    /// A focused field driven as the Mac shell drives it: the modifiers held (fn as `.function`, ⌃ with its side's bit),
    /// what the shell alone can tell (a key or a click anywhere, the pointer moved), the time.
    final class Rig {
        /// What the shell reads of the system.
        final class World: @unchecked Sendable {
            var held: Modifiers = []
            var now: TimeInterval = 100
            var keyElsewhere = false, clicked = false, moved = false
            var fnAction: FnKeyAction?
        }

        let world = World()
        let host: FakeHost
        var held: Modifiers {
            get { world.held }
            set { world.held = newValue }
        }
        var now: TimeInterval { world.now }

        /// `file`: a config file's text the settings are read from (a key a test sets, `voiceLimitMinutes`), the rig's
        /// own on top; none: the defaults.
        init(voice: Bool = true, supported: Bool = true, actionKey: ActionKey = .enter, file: String? = nil) {
            var services = SessionServices(loadSettings: {
                var config = file.flatMap { try? JSONDecoder().decode(Config.self, from: Data($0.utf8)) } ?? Config.default
                config.uiLanguage = "en"
                config.inputLanguages = [.chinese, .english]
                config.defaultInput = .chinese
                config.voiceInput = voice
                config.actionKey = actionKey
                return config
            })
            let world = world
            services.levelOne = { .engine(FakeEngine()) }
            services.voiceSupported = { supported }
            services.isVoiceKeyHeld = { world.held.contains(.function) }
            services.keyPressedWithin = { _ in world.keyElsewhere }
            services.pointerUsedWithin = { _ in world.clicked }
            services.pointerMovedWithin = { _ in world.moved }
            services.fnKeyAction = { world.fnAction }
            services.uptime = { world.now }
            host = FakeHost(services: services)
            host.focus()
        }

        func fn(_ down: Bool) {
            if down { held.insert(.function) } else { held.remove(.function) }
            host.modifiers(ModifierChange(key: .function, modifiers: held, timestamp: now))
        }

        func control(_ down: Bool, _ side: Key.Side = .left) {
            if down { held.formUnion([.control, Modifiers.side(side, of: .control)]) } else { held.remove(Modifiers.side(side, of: .control)) }
            if held.isDisjoint(with: Modifiers.sides(of: .control)) { held.remove(.control) }
            host.modifiers(ModifierChange(key: .modifier(.control, side), modifiers: held, timestamp: now))
        }

        func shift(_ down: Bool) {
            if down { held.formUnion([.shift, .leftShift]) } else { held.subtract([.shift, .leftShift]) }
            host.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: held, timestamp: now))
        }

        func option(_ down: Bool) {
            if down { held.formUnion([.option, .leftOption]) } else { held.subtract([.option, .leftOption]) }
            host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: held, timestamp: now))
        }

        func wait(_ seconds: TimeInterval) {
            world.now += seconds
            host.fireTimers { (host.timerDelays[$0] ?? 0) <= seconds }
        }

        /// fn and ⌃ tapped together: fn first or ⌃ first, the first of them let go first or last.
        func tapPair(controlFirst: Bool = false, side: Key.Side = .left, fnUpFirst: Bool = true) {
            if controlFirst { control(true, side); fn(true) } else { fn(true); control(true, side) }
            wait(0.1)
            if fnUpFirst { fn(false); control(false, side) } else { control(false, side); fn(false) }
        }

        var starts: [Int] { host.platformActions.compactMap { if case let .startVoice(id, _) = $0 { id } else { nil } } }
        var stops: [Int] { host.platformActions.compactMap { if case let .stopVoice(id) = $0 { id } else { nil } } }
        var cancels: [Int] { host.platformActions.compactMap { if case let .cancelVoice(id) = $0 { id } else { nil } } }
        var notices: [String] { host.outputs.compactMap { if case let .notice(text) = $0 { text } else { nil } } }

        /// Hands-free dictation started by the pair, "hello world" heard: its id.
        func handsFree() throws -> Int {
            tapPair()
            let id = try #require(starts.last, "no dictation: \(host.platformActions)")
            host.send(.voice(.text("hello world", id: id)))
            return id
        }
    }

    func voiceOn<T>(_ body: () throws -> T) async rethrows -> T {
        try await Features.$voiceInputInTests.withValue(true) { try await withInterfaceLanguage("en") { try body() } }
    }

    @Test func theMacHasThePairAndWindowsNone() {
        #expect(ModifierRoles.mac.voiceToggle == .control && ModifierRoles.windows.voiceToggle == nil)
    }

    // MARK: Starting and stopping

    @Test(arguments: [false, true], [Key.Side.left, .right])
    func theTapStartsAtOnceInEitherOrderAndTheSameTapStops(_ controlFirst: Bool, _ side: Key.Side) async throws {
        try await voiceOn {
            let rig = Rig()
            rig.tapPair(controlFirst: controlFirst, side: side, fnUpFirst: !controlFirst)
            let id = try #require(rig.starts.last, "\(rig.host.platformActions)")
            #expect(rig.starts.count == 1 && rig.host.composer.listensHandsFree)
            // No key held, a while: it goes on.
            rig.wait(5)
            #expect(rig.host.composer.voice == .listening(id: id, text: "") && rig.stops.isEmpty)
            rig.host.send(.voice(.text("hello world", id: id)))
            rig.tapPair(controlFirst: controlFirst, side: side)
            #expect(rig.stops == [id] && rig.starts.count == 1, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world"))
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.document == "hello world", "\(rig.host.document)")
            #expect(rig.host.composer.voice == .off && rig.notices.isEmpty, "\(rig.notices)")
        }
    }

    /// What comes between the first of the pair going down and the first coming up.
    enum Between: String, CaseIterable, Sendable {
        case keyTheInputMethodSees, keyOnlyTheSystemSees, shift, click, pointerMoved
    }

    @Test(arguments: Between.allCases)
    func anythingBetweenMakesItNoTap(_ between: Between) async throws {
        await voiceOn {
            let rig = Rig()
            rig.fn(true)
            rig.control(true)
            switch between {
            case .keyTheInputMethodSees: rig.host.press(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}", modifiers: .control))
            case .keyOnlyTheSystemSees: rig.world.keyElsewhere = true
            case .shift:
                rig.shift(true)
                rig.shift(false)
            case .click: rig.world.clicked = true
            case .pointerMoved: rig.world.moved = true
            }
            rig.wait(0.1)
            rig.fn(false)
            rig.control(false)
            rig.wait(1)
            #expect(rig.starts.isEmpty && rig.host.composer.voice == .off, "\(rig.host.platformActions)")
            #expect(rig.notices.isEmpty, "\(rig.notices)")
        }
    }

    @Test func withAModifierAlreadyHeldItIsNoTap() async throws {
        await voiceOn {
            let rig = Rig()
            rig.shift(true)
            rig.tapPair()
            rig.shift(false)
            #expect(rig.starts.isEmpty, "\(rig.host.platformActions)")
        }
    }

    @Test func controlJoiningFnBeforeTheHoldStartsMakesItThePairs() async throws {
        await voiceOn {
            let rig = Rig()
            rig.fn(true)
            rig.wait(0.3)
            rig.control(true)
            rig.wait(1)  // past the hold's 0.45 s: no hold
            #expect(rig.starts.isEmpty, "\(rig.host.platformActions)")
            rig.fn(false)
            #expect(rig.starts.count == 1 && rig.host.composer.listensHandsFree, "\(rig.host.platformActions)")
            rig.control(false)
            #expect(rig.starts.count == 1 && rig.stops.isEmpty && rig.cancels.isEmpty, "\(rig.host.platformActions)")
        }
    }

    @Test func controlJoiningAHoldThatRecordsChangesNothing() async throws {
        try await voiceOn {
            let rig = Rig()
            rig.fn(true)
            rig.wait(1)
            let id = try #require(rig.starts.last, "no hold: \(rig.host.platformActions)")
            #expect(!rig.host.composer.listensHandsFree)
            rig.host.send(.voice(.text("hello", id: id)))
            rig.control(true)
            rig.control(false)
            #expect(rig.starts.count == 1 && rig.stops.isEmpty && rig.host.composer.voice != .off, "\(rig.host.platformActions)")
            rig.fn(false)
            #expect(rig.stops == [id] && rig.starts.count == 1, "\(rig.host.platformActions)")
        }
    }

    @Test(arguments: [(false, true), (true, false)])
    func voiceOffOrUnsupportedTheTapDoesNothing(_ voice: Bool, _ supported: Bool) async throws {
        await voiceOn {
            let rig = Rig(voice: voice, supported: supported)
            let start = rig.host.outputs.count
            rig.tapPair()
            rig.wait(1)
            #expect(rig.starts.isEmpty && rig.host.composer.voice == .off)
            #expect(rig.host.outputs.dropFirst(start).allSatisfy {
                switch $0 {
                case .notice: false
                case let .panel(model): model == nil
                default: true
                }
            }, "\(rig.host.outputs.dropFirst(start))")
        }
    }

    // MARK: While it records

    @Test func escCancelsAndNothingGoesIn() async throws {
        try await voiceOn {
            let rig = Rig()
            let id = try rig.handsFree()
            #expect(rig.host.press(FakeHost.escape))
            #expect(rig.cancels == [id] && rig.host.composer.voice == .off)
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.document.isEmpty && rig.host.composer.draft.isEmpty)
        }
    }

    @Test(arguments: [SessionEvent.pointerDown, .blur])
    func aClickOrLeavingTheFieldDropsIt(_ event: SessionEvent) async throws {
        try await voiceOn {
            let rig = Rig()
            let id = try rig.handsFree()
            rig.host.send(event)
            #expect(rig.cancels == [id] && rig.host.composer.voice == .off, "\(rig.host.platformActions)")
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        }
    }

    @Test func fnHeldAloneDoesNothing() async throws {
        try await voiceOn {
            let rig = Rig()
            let id = try rig.handsFree()
            rig.fn(true)
            rig.wait(2)
            rig.fn(false)
            rig.wait(1)
            #expect(rig.starts == [id] && rig.stops.isEmpty && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .listening(id: id, text: "hello world") && rig.notices.isEmpty)
        }
    }

    /// Any other key: what was heard so far goes in first, then the key does what it does (here: starts pinyin); the
    /// recognizer's late answer adds nothing.
    @Test func anotherKeyPutsTheWordsHeardInFirst() async throws {
        try await voiceOn {
            let rig = Rig()
            let id = try rig.handsFree()
            rig.host.press(KeyEvent(keyCode: 0, characters: "a"))
            #expect(rig.cancels == [id] && rig.host.composer.voice == .off, "\(rig.host.platformActions)")
            #expect(rig.host.document == "hello world", "\(rig.host.document)")
            #expect(rig.host.composer.engineState.isComposing, "the key didn't start pinyin")
            rig.host.send(.voice(.finished("hello world again", id: id)))
            #expect(rig.host.document == "hello world", "\(rig.host.document)")
        }
    }

    /// The action key with a command typed: stops (once) and runs it once recognized, as during a hold. Space, where it
    /// is the action key, too.
    @Test(arguments: [ActionKey.enter, .optionSpace, .space])
    func theActionKeyStopsAndRunsOnceRecognized(_ key: ActionKey) async throws {
        try await voiceOn {
            let rig = Rig(actionKey: key)
            rig.host.type("@i")
            rig.host.press(FakeHost.tab)
            #expect(rig.host.composer.draftCommand != nil, "no command draft: \(rig.host.composer.draft)")
            let id = try rig.handsFree()
            let press = switch key {
            case .optionSpace: KeyEvent(keyCode: VirtualKey.space, characters: " ", modifiers: .option)
            case .space: FakeHost.space
            default: FakeHost.enter
            }
            rig.host.press(press)
            #expect(rig.stops == [id] && rig.host.composer.actsAfterVoice, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world"))
        }
    }

    /// A tap of ⌥, the action key so set: no key is held hands-free, so it is a tap, and runs the command once recognized.
    @Test func aTapOfOptionTheActionKeyStopsAndRunsOnceRecognized() async throws {
        try await voiceOn {
            let rig = Rig(actionKey: .optionTap)
            rig.host.type("@i")
            rig.host.press(FakeHost.tab)
            let id = try rig.handsFree()
            rig.option(true)
            rig.wait(0.1)
            rig.option(false)
            #expect(rig.stops == [id] && rig.host.composer.actsAfterVoice, "\(rig.host.platformActions)")
        }
    }

    // MARK: The footer

    @Test(arguments: ["en", "zh-Hans"])
    func theFooterSaysToTapThePairAgain(_ language: String) {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        _ = composer.handleFlagsChanged(key: .function, modifiers: .function, timestamp: 1)
        _ = composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: [.function, .control, .leftControl], timestamp: 1.05)
        _ = composer.handleFlagsChanged(key: .function, modifiers: [.control, .leftControl], timestamp: 1.1)
        #expect(composer.listensHandsFree, "\(composer.voice)")
        let footer = PanelPresenter(config: .default, language: language, terms: .mac).model(for: composer).footer
        #expect(footer == (language == "en" ? "Press fn ⌃ again to stop · Esc cancel" : "再按 fn ⌃ 结束 · Esc 取消"), "\(footer)")
    }

    @Test(arguments: [ActionKey.enter, .optionSpace, .optionTap])
    func handsFreeWithACommandTheFooterOffersTheActionKey(_ key: ActionKey) async throws {
        try await voiceOn {
            let rig = Rig(actionKey: key)
            rig.host.type("@i")
            rig.host.press(FakeHost.tab)
            _ = try rig.handsFree()
            let named = ["⏎", "⌥Space", "Tap ⌥"][[ActionKey.enter, .optionSpace, .optionTap].firstIndex(of: key) ?? 0]
            #expect(rig.host.panel?.footer == "Press fn ⌃ again to stop · \(named) run now · Esc cancel", "\(rig.host.panel?.footer ?? "")")
        }
    }
}

/// The review's fixes around fn: a quick tap says how to talk only where macOS does nothing on fn (B1); with fn held,
/// ⌥Space runs a command as ⏎ does, and the footer offers it (B4); the advice for Change Input Source and the doctor's
/// fix (B2).
@Suite(.serialized)
struct VoiceFnReviewTests {
    func tap(_ action: FnKeyAction?) -> [Composer.Effect] {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        composer.fnKeyAction = { action }
        _ = composer.handleFlagsChanged(key: .function, modifiers: .function, timestamp: 1)
        return composer.handleFlagsChanged(key: .function, modifiers: [], timestamp: 1.1)
    }

    @Test func aQuickTapSaysHowToTalkOnlyWhereMacOSDoesNothingOnFn() {
        let notice = Composer.Effect.notice(Composer.Messages.chinese.holdToTalk)
        #expect(tap(.nothing) == [notice])
        for action in [FnKeyAction.changeInputSource, .emojiAndSymbols, .dictation, .systemDefault, .other(7), nil] {
            #expect(tap(action).isEmpty, "\(String(describing: action))")
        }
    }

    /// Windows' right Ctrl: a bare Ctrl's tap is no system's action, so it says how to talk as before, with no fact told.
    @Test func theRightCtrlsTapStillSaysHowToTalk() {
        let composer = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: .enter)
        composer.modifierRoles = .windows
        let ctrl = Key.modifier(.control, .right)
        _ = composer.handleFlagsChanged(key: ctrl, modifiers: [.control, .rightControl], timestamp: 1)
        #expect(composer.handleFlagsChanged(key: ctrl, modifiers: [], timestamp: 1.1) == [.notice(composer.messages.holdToTalk)])
    }

    @Test func withFnHeldOptionSpaceRunsTheCommandOnceRecognizedAndTheFooterSaysSo() async throws {
        try await Features.$voiceInputInTests.withValue(true) {
            try await withInterfaceLanguage("en") {
                let rig = VoicePairTests.Rig(actionKey: .optionSpace)
                rig.host.type("@i")
                rig.host.press(FakeHost.tab)
                rig.fn(true)
                rig.wait(1)
                let id = try #require(rig.starts.last, "no hold: \(rig.host.platformActions)")
                #expect(rig.host.panel?.footer == "Release fn to stop · ⌥Space run now · Esc cancel", "\(rig.host.panel?.footer ?? "")")
                rig.host.send(.voice(.text("hello world", id: id)))
                rig.option(true)
                rig.host.press(KeyEvent(keyCode: VirtualKey.space, characters: " ", modifiers: .option))
                #expect(rig.stops == [id] && rig.host.composer.actsAfterVoice, "\(rig.host.platformActions)")
                rig.option(false)
                rig.fn(false)
                #expect(rig.stops == [id], "stopped again at the release: \(rig.host.platformActions)")
            }
        }
    }

    /// A tap of ⌥ is none with fn held, and Space alone is a key that ends the hold: neither is offered.
    @Test(arguments: [ActionKey.optionTap, .space])
    func withAnotherActionKeyTheHoldFooterOffersNone(_ key: ActionKey) async throws {
        await Features.$voiceInputInTests.withValue(true) {
            await withInterfaceLanguage("en") {
                let rig = VoicePairTests.Rig(actionKey: key)
                rig.host.type("@i")
                rig.host.press(FakeHost.tab)
                #expect(rig.host.composer.draftCommand != nil)
                rig.fn(true)
                rig.wait(1)
                #expect(rig.host.panel?.footer == "Release fn to stop · Esc cancel", "\(key): \(rig.host.panel?.footer ?? "")")
            }
        }
    }

    @Test func changeInputSourcesAdviceSaysWhatSwitchesThen() throws {
        let en = try #require(FnKeyAction.changeInputSource.voiceAdvice(in: InterfaceWords(language: "en")))
        #expect(en.contains("“Do Nothing”") && en.contains("no longer switches input sources") && en.contains("⌃Space")
                    && en.contains("“Select the previous input source”"), "\(en)")
        let zh = try #require(FnKeyAction.changeInputSource.voiceAdvice(in: InterfaceWords(language: "zh-Hans")))
        #expect(zh.contains("不再切换输入法") && zh.contains("⌃空格") && zh.contains("「选择上一个输入法」"), "\(zh)")
        // The other actions don't name it.
        let emoji = try #require(FnKeyAction.emojiAndSymbols.voiceAdvice(in: InterfaceWords(language: "en")))
        #expect(!emoji.contains("⌃Space"))
    }

    @Test func theDoctorsFindingOpensTheKeyboardSettings() throws {
        var facts = Doctor.Facts()
        var config = Config.default
        config.voiceInput = true
        facts.config = config
        facts.fnKey = .changeInputSource
        let finding = try #require(Doctor.findings(facts, chinese: false).first { $0.title.hasPrefix("Hold fn to talk") })
        #expect(finding.status == .warning && finding.fix == .openPrivacy(.keyboard))
        #expect(Doctor.PrivacyPane.keyboard.url.absoluteString == "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
        #expect(Doctor.PrivacyPane.microphone.url.absoluteString
                    == "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        let environment = AIConfig.Environment(language: "en")
        let preview = try #require(Doctor.fixPreview([.openPrivacy(.keyboard)], config: config, environment: environment))
        #expect(preview.rows.contains { $0.label == "Open System Settings → Keyboard" && $0.action == .openPrivacy(.keyboard) },
                "\(preview.rows)")
    }
}
