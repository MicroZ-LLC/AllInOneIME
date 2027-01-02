import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

@MainActor
final class TrialsDoor: ObservableObject {
    static let shared = TrialsDoor()
    static let clicks = 5
    @Published var isOpen = false

    func shows(_ config: Config) -> Bool { isOpen || !config.trials.isEmpty }
}

struct VersionIcon: View {
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            .onTapGesture(count: TrialsDoor.clicks) { TrialsDoor.shared.isOpen = true }
    }
}

struct TrialsSection: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var door = TrialsDoor.shared

    var body: some View {
        if door.shows(model.config) {
            BlockSection {
                ForEach(Trial.allCases.filter { $0 != .voiceModel || SpeechHelper.runsHere }) { trial in
                    BlockToggle(isOn: Binding(get: { model.config.tries(trial) }, set: { model.setTrial(trial, on: $0) })) {
                        explained(trial.title, trial.note)
                    }
                    if trial == .startGame, model.config.tries(.startGame) {
                        Button(tr("玩一次", "Play It")) { StartWindow.open() }
                    }
                    if trial == .voiceModel, model.config.tries(.voiceModel) { SpeechModelRow() }
                }
            } header: {
                Text(tr("试验功能", "Trial Features"))
            }
            .disabled(!model.canSave)
        }
    }
}

extension SettingsModel {
    func setTrial(_ trial: Trial, on: Bool) {
        config.setTrial(trial, on: on)
        save()
        if trial == .newMarks, persists { NewFeatures.shared.follow(config) }
        if trial == .voiceMode { ExtensionSourceController.postChanged() }
    }
}

extension Trial {
    var title: String {
        switch self {
        case .scriptMaker: tr("让 AI 写命令", "Let AI write commands")
        case .pinyinOffer: tr("忘切中文时按 Tab 转换", "Tab turns pinyin into Chinese")
        case .reselect: tr("选中打错的字重新选", "Pick again for selected Chinese")
        case .voiceModel: tr("说话中英混着也听得准", "Better at mixed Chinese and English")
        case .voiceMode: tr("语音模式", "Voice Mode")
        case .newMarks: tr("新功能标蓝点", "Blue marks on new features")
        case .startGame: tr("新手引导小游戏", "Getting started as a game")
        }
    }

    var note: String {
        switch self {
        case .scriptMaker:
            tr("在「命令」里点「添加命令…」，说你想要什么，AI 写成一个小命令。",
               "Click Add Command… in Commands and say what you want: the AI writes a small command.")
        case .pinyinOffer:
            tr("用英文打了一串拼音时，光标旁会提示中文，按 Tab 换过去。",
               "When you typed pinyin in English, the Chinese shows beside the cursor. Press Tab to use it.")
        case .reselect:
            tr("选中 1 到 4 个中文字，按魔法键，重新列出候选。",
               "Select 1 to 4 Chinese characters and press the magic key to see the candidates again.")
        case .voiceModel:
            tr("语音输入改用 Qwen3-ASR，黑话库里的词也认得。在这台 Mac 上识别，不上传。",
               "Voice typing uses Qwen3-ASR and knows the words in your jargon list. Recognized on this Mac, never uploaded.")
        case .voiceMode:
            tr("屏幕底部常驻一个入口。点一下开始说，再点一下，字进光标所在的输入框。",
               "Stays at the bottom of the screen. Click to talk and click again: the text goes where the cursor is.")
        case .newMarks:
            tr("更新后，新功能旁边有蓝色记号。看过或用过就没了。",
               "After an update, new features have a blue mark. It goes away once you've looked at the feature or used it.")
        case .startGame:
            tr("把“开始使用”变成几个小关，动手试一试。", "Turns Get Started into a few small levels to try by hand.")
        }
    }
}
