import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct StartGameKeys: Equatable {
    struct Seen: Equatable {
        var way = StartGame.Way.typed
        var draft = ""
    }

    var before = Seen(), after = Seen()

    func way(for level: StartGame.Level?) -> StartGame.Way {
        level.map { [before.way, after.way].contains($0.way) ? $0.way : before.way } ?? before.way
    }
}

extension StartModel {
    var playsGame: Bool { step >= 3 && game?.level != nil }
    var gameSteps: Int { game == nil ? 0 : 1 }
    var shownStep: Int { game == nil || step < 3 ? step : playsGame ? 3 : step + 1 }

    func beginGame(_ config: Config) {
        game = StartGame(address: StartGame.sampleAddress, sentence: StartGame.sampleSentence, typesPinyin: Self.turnsLettersIntoChinese(config))
        StartGameStage.model = self
        ClipboardHistoryShared.practice = { StartGameStage.practice }
    }

    func offerImproving() {
        if step == 3 || playsGame { game?.aiIsReady() }
    }

    func goOn(_ config: Config, skipping: Bool = false) {
        game?.typesPinyin(Self.turnsLettersIntoChinese(config))
        if skipping { game?.skip() } else { game?.next() }
        gameKeys = StartGameKeys()
    }

    private static func turnsLettersIntoChinese(_ config: Config) -> Bool {
        config.typedChinese != nil && config.typedPinyin == .full && LanguagePackManager.shared.isInstalled(.chinesePinyin)
    }
}

@MainActor
enum StartGameStage {
    static let settles: TimeInterval = 0.2
    static weak var model: StartModel?
    static var isFront: () -> Bool = { StartWindow.isKey }

    private static var playing: StartModel? {
        guard let model, model.playsGame, isFront() else { return nil }
        return model
    }

    static var practice: [ClipboardHistoryItem]? {
        guard playing?.game?.level == .clipboard else { return nil }
        let now = Date()
        return [StartGame.sampleOrder, StartGame.sampleAddress, StartGame.sampleLink].enumerated().map { place, text in
            ClipboardHistoryItem(text: text, copiedAt: now.addingTimeInterval(-60 * Double(place + 1)))
        }
    }

    static func keyComes(to controller: AllInOneIMEInputController) {
        guard let playing else { return }
        controller.session.practiceFieldIsNoPasswordField()
        playing.gameKeys.before = seen(controller)
    }

    static func keyWent(to controller: AllInOneIMEInputController) {
        guard let playing else { return }
        playing.gameKeys.after = seen(controller)
        DispatchQueue.main.asyncAfter(deadline: .now() + settles) { [weak controller] in
            guard let controller, let playing = Self.playing else { return }
            playing.gameKeys.after = seen(controller)
        }
    }

    static func clearOfField(_ rect: NSRect) -> NSRect {
        guard playing != nil, let editor = NSApp.keyWindow?.firstResponder as? NSTextView, let window = editor.window else { return rect }
        return below(window.convertToScreen(editor.convert(editor.bounds, to: nil)), rect)
    }

    static func below(_ field: NSRect, _ rect: NSRect) -> NSRect {
        let bottom = min(rect.minY, field.minY)
        return NSRect(x: rect.minX, y: bottom, width: rect.width, height: rect.maxY - bottom)
    }

    private static func seen(_ controller: AllInOneIMEInputController) -> StartGameKeys.Seen {
        let composer = controller.composer
        if controller.session.clipboardShown { return .init(way: .clipboardHistory) }
        if composer.isLevelTwo { return .init(way: .answer) }
        guard let words = composer.wordsAfterMagicKey else { return .init() }
        return .init(way: composer.selection == nil ? .magicKey : .selection, draft: words)
    }
}

@MainActor
enum StartGameHand {
    static let pause: Duration = .milliseconds(900)

    static func press(_ keys: [StartGame.Key], prefix: String, chord: KeyShortcut?, while goesOn: @MainActor () -> Bool) async {
        for key in keys {
            guard goesOn(), StartWindow.isKey, AXIsProcessTrusted() else { return }
            StartView.post(strokes(key, prefix: prefix, chord: chord))
            try? await Task.sleep(for: pause)
        }
    }

    static func strokes(_ key: StartGame.Key, prefix: String, chord: KeyShortcut?) -> [StartModel.Stroke] {
        switch key {
        case .magicKey: StartModel.strokes(for: prefix, cancelFirst: false, chord: chord).map(asKey)
        case let .text(text): StartModel.strokes(for: text, cancelFirst: false).map(asKey)
        case .history: [.init(keyCode: 0x09, shift: false, characters: "", held: .control)]
        case .selectAll: [.init(keyCode: 0x00, shift: false, characters: "", held: .command)]
        case .down: [.init(keyCode: VirtualKey.down, shift: false, characters: "")]
        case .enter: [.init(keyCode: VirtualKey.returnKey, shift: false, characters: "")]
        }
    }

    private static func asKey(_ stroke: StartModel.Stroke) -> StartModel.Stroke {
        guard !stroke.characters.isEmpty, let layout = KeyboardLayout.current() else { return stroke }
        for shift in [false, true] {
            for code in [stroke.keyCode] + Array(0..<VirtualKey.space + 2) where types(stroke.characters, code, shift, on: layout) {
                return .init(keyCode: code, shift: shift, characters: "")
            }
        }
        return stroke
    }

    static func types(_ characters: String, _ code: UInt16, _ shift: Bool, on layout: KeyboardLayout) -> Bool {
        var state: UInt32 = 0
        return layout.translate(code, shift ? .shift : [], state: &state, deadKeys: true) == characters
    }
}
