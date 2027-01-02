import AllInOneIMECore

extension StartGame {
    static var sampleAddress: String { tr("中山路 18 号 3 楼", "18 Park Road, 3rd floor") }
    static var sampleOrder: String { tr("订单号 20261", "Order no. 20261") }
    static let sampleLink = "https://example.com/meeting"
    static var sampleSentence: String { tr("行 周五给你", "ok u get it fri") }

    static func shown(level number: Int) -> StartGame {
        var game = StartGame(address: sampleAddress, sentence: sampleSentence, typesPinyin: true)
        if number > 3 { game.aiIsReady() }
        for _ in 1..<number { game.skip() }
        return game
    }
}

extension StartGame.Level {
    var title: String {
        switch self {
        case .sum: tr("算账", "Do a sum")
        case .clipboard: tr("找回复制过的", "Bring back something you copied")
        case .chinese: tr("字母变中文", "Turn letters into Chinese")
        case .emoji: tr("找表情", "Find an emoji")
        case .improve: tr("润色一句话", "Polish a sentence")
        }
    }

    var friendAsks: String {
        switch self {
        case .sum: tr("昨晚三个人吃了 486，一人多少？", "Dinner was 486 for three of us. How much each?")
        case .clipboard: tr("你新家地址再发我一下？", "What's your new address again?")
        case .chinese: tr("那我周六几点过来？", "What time should I come on Saturday?")
        case .emoji: tr("新家弄好啦，周六庆祝一下？", "The new place is ready! Celebrate on Saturday?")
        case .improve: tr("周五能把方案给我吗？", "Can I have the plan by Friday?")
        }
    }

    var friendThanks: String {
        switch self {
        case .sum: tr("收到，转你了！", "Got it, sending it now!")
        case .clipboard: tr("好，记下了。", "Great, noted.")
        case .chinese, .emoji: tr("行，周六见！", "See you Saturday!")
        case .improve: tr("好的，辛苦了。", "Perfect, thank you.")
        }
    }

    func hint(_ magicKey: String) -> String {
        switch self {
        case .sum: tr("不用开计算器，在输入框里直接算。", "No calculator needed: work it out right in the field.")
        case .clipboard:
            tr("你复制过地址，后来又复制了订单号。按 ⌃V，用 ↓ 选到地址。",
               "You copied the address, then an order number. Press ⌃V and go down to the address.")
        case .chinese:
            tr("想打“下午三点”，忘了切中文。选中这串字母，再按 \(magicKey)。",
               "You meant 下午三点 but forgot to switch to Chinese. Select the letters, then press \(magicKey).")
        case .emoji: tr("不用翻表情面板，打名字就有。", "No emoji picker needed: type its name.")
        case .improve:
            tr("随手写的一句，让 AI 改得体面些。会用掉一次 AI。", "A rough reply, made presentable by the AI. It uses one AI request.")
        }
    }

    func later(_ magicKey: String) -> String {
        switch self {
        case .sum: tr("以后要算数，按 \(magicKey)，打算式，再按 ⏎。", "Whenever you need a sum: \(magicKey), the sum, then ⏎.")
        case .clipboard:
            tr("以后按 ⌃V，就能找回之前复制的。只存在这台 Mac 上。", "⌃V brings back what you copied earlier. It's kept on this Mac only.")
        case .chinese:
            tr("以后忘了切中文，选中字母，按 \(magicKey)，再按 ⏎。", "Forgot to switch? Select the letters, press \(magicKey), then ⏎.")
        case .emoji: tr("以后要表情或箭头，按 \(magicKey)，打它的名字。", "For an emoji or an arrow: \(magicKey), then its name.")
        case .improve:
            tr("以后发之前想改一改，选中它，按 \(magicKey)，打 improve。", "Before you send something: select it, press \(magicKey), type improve.")
        }
    }
}

extension StartGame.Key {
    func cap(_ magicKey: String) -> String {
        switch self {
        case .magicKey: magicKey
        case let .text(text): text
        case .history: "⌃V"
        case .selectAll: "⌘A"
        case .down: "↓"
        case .enter: "⏎"
        }
    }
}

extension StartGame.Said {
    var text: String? {
        switch self {
        case .nothing, .passed: nil
        case .anotherWay: tr("答案对了！再用上面的键试一次。", "Right answer! Now try it with the keys above.")
        case .anotherText: tr("放进去的不是这个。再试一次。", "That's not the one. Try again.")
        }
    }
}
