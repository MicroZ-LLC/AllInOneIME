import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension SelfTest {
    static var startGameOnly: Bool { CommandLine.arguments.contains("--start-game-only") }

    static func startGame(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, userConfig: Data?) -> Int32 {
        let front = StartGameStage.isFront, history = controller.services.clipboardHistory, password = controller.passwordField
        defer { (StartGameStage.isFront, controller.services.clipboardHistory, controller.passwordField) = (front, history, password) }
        controller.passwordField = { false }
        (settings.typeOut, settings.typeOutMistakes) = (false, false)
        controller.services.loadSettings = { SelfTest.settings }
        controller.services.clipboardHistory = ClipboardHistoryServices(state: { .recording }, items: { StartGameStage.practice ?? [] })
        CandidatePanel.shared.alphaValue = 0
        controller.ensureEngine()
        controller.applySettings()
        let model = StartModel(defaults: UserDefaults(), ourSourceID: "")
        startGameOffDoesNothing(model, controller, client)
        startGameLevels(model, controller, client) { press(controller, client, "@", code: 0x13, flags: .shift) }
        settings.magicChord = KeyShortcut(keyCode: VirtualKey.space, modifiers: .option, name: "⌥Space")
        controller.applySettings()
        startGameLevels(model, controller, client) { _ = optionSpace(controller, client) }
        controller.deactivateServer(client)
        check((try? Data(contentsOf: Config.userURL)) == userConfig, "the user's config was left unchanged")
        return summary()
    }

    private static func startGameOffDoesNothing(_ model: StartModel, _ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        section("the start as a game, off: the start is as it was")
        StartGameStage.model = model
        StartGameStage.isFront = { true }
        model.start(currentSourceID: "")
        model.permissionsDone()
        check(!model.playsGame && model.shownStep == 3 && model.gameSteps == 0, "three of four steps")
        press(controller, client, "@", code: 0x13, flags: .shift)
        check(model.gameKeys == StartGameKeys() && StartGameStage.practice == nil, "no key is looked at and the clipboard history is the user's")
        controller.cancelComposition()
    }

    private static func startGameLevels(_ model: StartModel, _ controller: AllInOneIMEInputController, _ client: FakeTextClient,
                                        magicKey: () -> Void) {
        section("the start as a game: each level by its own keys, the magic key \(settings.magicChord.map { "\($0)" } ?? "@")", needs: .composing)
        model.game = StartGame(address: StartGame.sampleAddress, sentence: StartGame.sampleSentence, typesPinyin: true)
        StartGameStage.isFront = { false }
        check(StartGameStage.practice == nil, "behind another window the clipboard history is the user's")
        StartGameStage.isFront = { true }
        controller.composer.setInputMode(.english)

        startGameField(model, controller, client)
        press(controller, client, "\r", code: VirtualKey.returnKey)
        check(said(model, client, "162") == .nothing, "nothing typed, nothing said")
        magicKey()
        type(StartGame.sum, controller, client)
        check(model.gameKeys.after == .init(way: .magicKey, draft: StartGame.sum), "the sum is seen as typed (\(model.gameKeys.after))")
        press(controller, client, "\r", code: VirtualKey.returnKey)
        check(said(model, client, nil) == .passed, "a sum by the magic key passes (\(client.document))")

        model.game?.next()
        startGameField(model, controller, client)
        check(controller.handle(controlV, client: client), "⌃V is taken")
        check(pump(timeout: 3) { controller.session.clipboardShown }, "the practice list shows")
        check(CandidatePanel.shared.view.model.rows.count == 3, "three rows (\(CandidatePanel.shared.view.model.rows.map(\.text)))")
        press(controller, client, "", code: VirtualKey.down)
        press(controller, client, "\r", code: VirtualKey.returnKey)
        check(said(model, client, nil) == .passed, "the address by ⌃V passes (\(client.document))")

        model.game?.next()
        startGameField(model, controller, client)
        client.selection = NSRange(location: 0, length: (client.document as NSString).length)
        magicKey()
        check(pump(timeout: 3) { model.gameKeys.after.way == .selection }, "the selection is seen (\(model.gameKeys.after), \(controller.panelModel().rows.map(\.text)))")
        press(controller, client, "\r", code: VirtualKey.returnKey)
        check(said(model, client, nil) == .passed, "the letters turned into Chinese pass (\(client.document))")
        model.game?.next()
        check(!model.playsGame && model.shownStep == 4 && model.gameSteps == 1, "then an AI is connected, four of five")
    }

    private static func startGameField(_ model: StartModel, _ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        controller.cancelComposition()
        model.gameKeys = StartGameKeys()
        (client.document, client.selection, client.insertionPoint, client.marked) = (model.game?.startText ?? "", nil, nil, "")
    }

    private static func said(_ model: StartModel, _ client: FakeTextClient, _ text: String?) -> StartGame.Said? {
        _ = pump(timeout: 0.3) { false }
        if text == nil { return model.game?.put(client.document, by: model.gameKeys.way(for: model.game?.level)) }
        return model.game?.put(client.document, by: .typed)
    }
}
