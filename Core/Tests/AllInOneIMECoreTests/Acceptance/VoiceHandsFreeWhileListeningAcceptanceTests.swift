import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for what happens while hands-free dictation listens (fn ⌃ tapped; the owner,
// 2026-12-01), written from the specification only (A1 to A7: VoiceHandsFreeAcceptanceTests.swift; the rig:
// VoiceRig.swift). The points, as each test names them:
// A8.  Esc: `cancelVoice`, nothing goes in, a late `finished` is ignored, the panel's mark goes.
// A9.  With a command draft: ⏎ or the keypad's Enter (the action key ⏎), ⌥Space, a tap of ⌥, Space (where the action key
//      is Space) each send one `stopVoice` and set `actsAfterVoice`; the command runs with the words once recognized.
// A10. fn held alone, however long, and let go: no stop, no cancel, no start, nothing said.
// A11. A click (`pointerDown`) or the focus leaving (`blur`): `cancelVoice`, nothing goes in, a late `finished` ignored.
// A12. Any other key: `cancelVoice` first, what the last `.text` held goes in (or into the draft), then the key does what
//      it does (a letter starts pinyin, a key not taken is the app's); a `finished` of that id later puts nothing in;
//      with nothing heard yet, nothing goes in and "没听清，再说一次" / "Didn't catch that, try again" is said.
// A13. The panel: the `.listening` mark, "正在听…" / "Listening…"; the footer "再按 fn ⌃ 结束 · Esc 取消" / "Press fn ⌃
//      again to stop · Esc cancel", with a command "再按 fn ⌃ 结束 · {the action key} 直接执行 · Esc 取消" / "Press fn ⌃
//      again to stop · {the action key} run now · Esc cancel"; once stopped, "识别中…" as after a hold.

@Suite("Voice input hands-free: while it listens")
struct VoiceHandsFreeWhileListeningAcceptanceTests {
    // MARK: A8 — Esc cancels

    @Test(arguments: [false, true])
    func escCancelsAndNothingGoesInEvenLater(_ withCommand: Bool) throws {
        let rig = VoiceRig()
        if withCommand { rig.improveDraft() }
        let draft = rig.host.composer.draft
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.press(FakeHost.escape)
        #expect(rig.cancels == 1 && rig.stops == 0, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree, "\(rig.host.composer.voice)")
        #expect(rig.host.panel?.statusIcon == nil, "the mark stayed: \(rig.host.panel.map { "\($0)" } ?? "")")
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        #expect(!rig.host.composer.draft.contains("hello world") && rig.host.composer.draft == draft,
                "\(rig.host.composer.draft)")
        #expect(rig.host.panel?.statusIcon == nil)
    }

    // MARK: A9 — the action key stops and runs the command once recognized

    /// The action key pressed while hands-free dictation listens, with the setting that makes it the action key.
    enum RunKey: String, CaseIterable, Sendable {
        case returnKey, keypadEnter, optionSpace, optionTap, space

        var actionKey: ActionKey {
            switch self {
            case .returnKey, .keypadEnter: .enter
            case .optionSpace: .optionSpace
            case .optionTap: .optionTap
            case .space: .space
            }
        }

        func press(on rig: VoiceRig) {
            switch self {
            case .returnKey: rig.host.press(FakeHost.enter)
            case .keypadEnter: rig.host.press(KeyEvent(keyCode: VirtualKey.keypadEnter, characters: "\u{3}"))
            case .optionSpace:
                rig.press(.left, .option)
                rig.host.press(KeyEvent(keyCode: VirtualKey.space, characters: " ", modifiers: .option))
                rig.release(.left, .option)
            case .optionTap:
                rig.press(.left, .option)
                rig.wait(0.1)
                rig.release(.left, .option)
            case .space: rig.host.press(FakeHost.space)
            }
        }
    }

    @Test(arguments: RunKey.allCases)
    func theActionKeyStopsOnceAndRunsTheCommandWithTheWordsOnceRecognized(_ key: RunKey) throws {
        let rig = VoiceRig(actionKey: key.actionKey)
        rig.improveDraft()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        key.press(on: rig)
        #expect(rig.stops == 1 && rig.cancels == 0, "\(key): \(rig.host.platformActions)")
        #expect(rig.host.composer.actsAfterVoice, "\(key): not set to run once recognized")
        #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world"), "\(rig.host.composer.voice)")
        #expect(rig.model.requests.isEmpty, "sent before the words were recognized")
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.host.settle(timeout: 15) { !rig.model.requests.isEmpty }
        let asked = rig.model.requests.map(PasswordFieldRig.requestText)
        #expect(asked.contains { $0.contains("hello world") }, "\(key): \(asked)")
        #expect(rig.stops == 1 && rig.cancels == 0, "\(key): \(rig.host.platformActions)")
    }

    // MARK: A10 — fn alone does nothing

    @Test(arguments: [0.1, 0.3, 0.6, 3.0])
    func fnHeldAloneAndLetGoDoesNothing(_ seconds: TimeInterval) throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        let actions = rig.host.platformActions.count, start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(seconds)
        rig.releaseFn()
        rig.wait(1)
        #expect(rig.host.platformActions.count == actions, "held \(seconds) s: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .listening(id: id, text: "hello world") && rig.host.composer.listensHandsFree,
                "held \(seconds) s: \(rig.host.composer.voice)")
        #expect(rig.noticesAlone(since: start).isEmpty && rig.notices(since: start).isEmpty,
                "held \(seconds) s: \(rig.noticesAlone(since: start))")
    }

    // MARK: A11 — a click or the focus leaving cancels

    /// What takes the user away: a click (`pointerDown`), the focus leaving (`blur`).
    enum Away: String, CaseIterable, Sendable {
        case click, focusLeaves

        var event: SessionEvent { self == .click ? .pointerDown : .blur }
    }

    @Test(arguments: Away.allCases)
    func aClickOrTheFocusLeavingCancelsAndNothingGoesInEvenLater(_ away: Away) throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.send(away.event)
        #expect(rig.cancels == 1 && rig.stops == 0, "\(away): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off, "\(away): \(rig.host.composer.voice)")
        #expect(rig.host.document.isEmpty, "\(away): \(rig.host.document)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        if away == .focusLeaves { rig.host.focus() }
        #expect(rig.host.document.isEmpty && rig.host.composer.draft.isEmpty, "\(away): \(rig.host.document)")
    }
}

// MARK: - A12 — any other key: what was heard goes in, then the key

extension VoiceHandsFreeWhileListeningAcceptanceTests {
    /// Where what was heard went in since the output `start`: the first output putting `text` in the field.
    private func putIn(_ text: String, _ rig: VoiceRig, since start: Int) -> Int? {
        rig.host.outputs.indices.dropFirst(start).first { index in
            switch rig.host.outputs[index] {
            case let .commit(put), let .commitAfterKey(put), let .typeOut(put), let .replace(put, _): put.contains(text)
            default: false
            }
        }
    }

    private func cancelled(_ id: Int, _ rig: VoiceRig, since start: Int) -> Int? {
        rig.host.outputs.indices.dropFirst(start).first { rig.host.outputs[$0] == .platform(.cancelVoice(id: id)) }
    }

    @Test func aLetterPutsInWhatWasLastHeardThenStartsPinyin() throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello", id: id)))
        rig.host.send(.voice(.text("hello world", id: id)))
        let start = rig.host.outputs.count
        rig.host.type("n")
        #expect(rig.cancels == 1 && rig.stops == 0, "\(rig.host.platformActions)")
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
        let cancel = cancelled(id, rig, since: start), put = putIn("hello world", rig, since: start)
        #expect(cancel != nil && put != nil && (cancel ?? .max) < (put ?? .min), "cancel \(String(describing: cancel)), put in \(String(describing: put))")
        #expect(rig.engine.rawInput == "n" && rig.host.composer.isComposing, "the letter didn't start pinyin: \(rig.engine.rawInput)")
        #expect(rig.host.composer.voice == .off)
        // The recognizer's final text of that recording comes later: nothing more goes in.
        rig.host.send(.voice(.finished("hello world and more", id: id)))
        rig.wait(1)
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
        #expect(rig.engine.rawInput == "n" && !rig.host.composer.draft.contains("more"), "\(rig.host.composer.draft)")
    }

    @Test func aKeyNotTakenPutsInWhatWasHeardAndGoesToTheApp() throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        let start = rig.host.outputs.count
        let taken = rig.host.press(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}"))
        #expect(!taken, "← wasn't handed to the app")
        #expect(rig.cancels == 1 && rig.stops == 0, "\(rig.host.platformActions)")
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
        let cancel = cancelled(id, rig, since: start), put = putIn("hello world", rig, since: start)
        #expect(cancel != nil && put != nil && (cancel ?? .max) < (put ?? .min))
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
    }

    @Test func withACommandDraftWhatWasHeardGoesIntoTheDraftThenTheKey() throws {
        let rig = VoiceRig()
        rig.improveDraft()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.type("n")
        #expect(rig.cancels == 1 && rig.stops == 0, "\(rig.host.platformActions)")
        #expect(rig.host.composer.draftCommand != nil && rig.host.composer.draft.contains("hello world"),
                "\(rig.host.composer.draft)")
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        #expect(rig.engine.rawInput == "n", "the letter didn't start pinyin: \(rig.engine.rawInput)")
        rig.host.send(.voice(.finished("hello world again", id: id)))
        #expect(!rig.host.composer.draft.contains("again"), "\(rig.host.composer.draft)")
        rig.host.settle(timeout: 0.3) { !rig.model.requests.isEmpty }
        #expect(rig.model.requests.isEmpty, "the command ran")
    }

    @Test(arguments: ["zh", "en"])
    func withNothingHeardYetNothingGoesInAndItSaysItDidNotCatchThat(_ ui: String) throws {
        let rig = VoiceRig(ui: ui)
        let id = try rig.listenHandsFree()
        let start = rig.host.outputs.count
        rig.host.type("n")
        #expect(rig.cancels == 1 && rig.stops == 0, "\(rig.host.platformActions)")
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        let didNotHear = ui == "zh" ? "没听清，再说一次" : "Didn't catch that, try again"
        #expect(rig.said(didNotHear, since: start), "\(rig.host.outputs.dropFirst(start))")
        #expect(rig.engine.rawInput == "n", "\(rig.engine.rawInput)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
    }
}

// MARK: - A13 — the panel

extension VoiceHandsFreeWhileListeningAcceptanceTests {
    /// The action key with a command draft, and how the footer names it in each interface language (the Chinese names as
    /// the specification has them; the English ones as the settings name these keys).
    static let runNowKeys: [(ActionKey, zh: String, en: String)] = [
        (.enter, "⏎", "⏎"), (.optionSpace, "⌥空格", "⌥Space"), (.optionTap, "单按 ⌥", "Tap ⌥"), (.space, "空格", "Space"),
        (.shortcut(KeyShortcut(keyCode: 0x26, modifiers: .command, name: "⌘J")), "⌘J", "⌘J"),
    ]

    @Test(arguments: ["zh", "en"])
    func whileListeningTheMarkTheStatusAndTheFooterSayHowToStop(_ ui: String) throws {
        let rig = VoiceRig(ui: ui)
        let id = try rig.listenHandsFree()
        let footer = ui == "zh" ? "再按 fn ⌃ 结束 · Esc 取消" : "Press fn ⌃ again to stop · Esc cancel"
        for heard in ["", "hello world"] {
            if !heard.isEmpty { rig.host.send(.voice(.text(heard, id: id))) }
            let model = try #require(rig.host.panel, "no panel")
            #expect(model.statusIcon == .listening, "heard \"\(heard)\": \(model)")
            #expect(model.statusText == (ui == "zh" ? "正在听…" : "Listening…"), "\(model.status)")
            #expect(model.footer == footer, "heard \"\(heard)\": \(model.footer)")
        }
    }

    @Test(arguments: ["zh", "en"], 0..<5)
    func withACommandTheFooterNamesTheActionKeyThatRunsItNow(_ ui: String, _ index: Int) throws {
        let (key, zh, en) = Self.runNowKeys[index]
        let rig = VoiceRig(ui: ui, actionKey: key)
        rig.improveDraft()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        let model = try #require(rig.host.panel, "no panel")
        let footer = ui == "zh" ? "再按 fn ⌃ 结束 · \(zh) 直接执行 · Esc 取消" : "Press fn ⌃ again to stop · \(en) run now · Esc cancel"
        #expect(model.statusIcon == .listening, "\(model)")
        #expect(model.footer == footer, "\(key): \(model.footer)")
    }

    /// Once stopped, as after a hold's release: the recognizing mark, "识别中…", the same footer.
    @Test(arguments: ["zh", "en"])
    func onceStoppedItIsRecognizingAsAfterAHold(_ ui: String) throws {
        let hold = VoiceRig(ui: ui), handsFree = VoiceRig(ui: ui)
        let held = try hold.listen(), free = try handsFree.listenHandsFree()
        hold.host.send(.voice(.text("hello world", id: held)))
        handsFree.host.send(.voice(.text("hello world", id: free)))
        hold.wait(0.5)
        hold.releaseFn()
        handsFree.tapPair()
        let afterHold = try #require(hold.host.panel), model = try #require(handsFree.host.panel, "no panel")
        #expect(model.statusIcon == .recognizing, "\(model)")
        #expect(model.statusText == (ui == "zh" ? "识别中…" : "Recognizing…"), "\(model.status)")
        #expect(model.footer == afterHold.footer, "hands-free \(model.footer), after a hold \(afterHold.footer)")
        #expect(model.inputLine == afterHold.inputLine, "\(model.inputLine ?? "none")")
    }
}
