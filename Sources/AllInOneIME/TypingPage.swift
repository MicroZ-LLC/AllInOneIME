import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension SettingsView {
    var typingPage: some View {
        ScrollViewReader { proxy in
            followingSpot(proxy) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        PageTitle(.common)
                        if hasTypingNotices { typingNotices }
                        MagicKeyCard(model: model)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) { blocks }
                    }
                    .modifier(SettingsPageFrame())
                }
            }
        }
    }

    private var hasTypingNotices: Bool {
        model.loadError != nil || assistant.showsChange || showsPackRows || assistant.issues.contains { SettingsPage.of($0.element.area) == .common }
    }

    private var typingNotices: some View {
        Form {
            loadErrorSection
            ProblemBanners(assistant: assistant, page: .common)
            ChangeCard(assistant: assistant)
            if showsPackRows { BlockSection { packRows }.disabled(!model.canSave) }
        }
        .modifier(FormInPage())
    }

    @ViewBuilder private var blocks: some View {
        let config = model.config
        InputLanguagesBlock(value: inputNames) { leave(to: .inputs) }
        if let input = config.inputs.first(where: { Self.hasOptions($0, config) }) {
            SettingsLinkBlock(symbol: "textformat", title: InputLinkRow.title(input, config), value: InputLinkRow.value(input, config)) {
                openLanguage(input)
            }
        }
        CandidateLayoutBlock(model: model) { leave(to: .candidates) }.settingsRow(.candidateLayout, shown: model.spot)
        AutocompleteBlock(model: model) { leave(to: .autocomplete) }
            .settingsRow(.autocomplete, shown: model.spot)
        if Features.voiceInput {
            VoiceBlock(model: model) { leave(to: .voice) }.settingsRow(.voiceInput, shown: model.spot)
        }
        ClipboardBlock(model: model) { leave(to: .clipboard) }.settingsRow(.clipboardHistory, shown: model.spot)
    }

    private var inputNames: String {
        let config = model.config
        return config.inputs.map { input in
            switch input {
            case .code: InputLinkRow.title(input, config)
            case let .language(language): SessionText.inputName(language, language: UIText.language, chinese: config.typedChinese)
            }
        }
        .joined(separator: " · ")
    }
}

struct InputLanguagesBlock: View {
    let value: String
    let open: () -> Void
    @ObservedObject var news = NewFeatures.shared

    var body: some View {
        SettingsLinkBlock(symbol: "globe", title: SettingsSpot.inputLanguages.title, value: value, isNew: news.leads(to: .inputs), open: open)
    }
}

struct BlockSwitch: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View { Toggle(title, isOn: $isOn).toggleStyle(.settingsSwitch).labelsHidden().controlSize(.small) }
}

struct BlockNote: View {
    let text: String
    var color = Color.quietText
    var whole = false

    var body: some View {
        Text(text).font(.system(size: whole ? 10.5 : 12)).foregroundStyle(color).lineLimit(whole ? nil : 2).minimumScaleFactor(whole ? 1 : 0.9)
            .fixedSize(horizontal: false, vertical: whole).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CandidateLayoutBlock: View {
    @ObservedObject var model: SettingsModel
    let more: () -> Void

    var body: some View {
        SettingsBlock(symbol: "list.bullet", title: SettingsSpot.candidateLayout.title) {
            BlockMore(title: SettingsSpot.candidateLayout.title, open: more)
        } content: {
            choice(.vertical, tr("竖排", "Vertical")) {
                VStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { mark($0, width: 16, height: 3.5) } }
            }
            choice(.horizontal, tr("横排", "Horizontal")) {
                HStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { mark($0, width: 6, height: 9) } }
            }
        }
        .onChange(of: model.config.candidateLayout) { model.save() }
    }

    private func mark(_ index: Int, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 1.5).fill(index == 0 ? Color.settingsAccent : Color.primary.opacity(0.3)).frame(width: width, height: height)
    }

    private func choice(_ layout: CandidateArrangement, _ name: String, @ViewBuilder picture: () -> some View) -> some View {
        let chosen = model.config.candidateLayout == layout, shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button { model.config.candidateLayout = layout } label: {
            HStack(spacing: 8) {
                picture().frame(width: 24)
                Text(name).font(.system(size: 13, weight: chosen ? .medium : .regular)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(shape.fill(chosen ? Color.settingsAccent.opacity(0.16) : Color.primary.opacity(0.05)))
            .overlay(shape.strokeBorder(chosen ? Color.settingsAccent : .clear, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!model.canSave)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct AutocompleteBlock: View {
    @ObservedObject var model: SettingsModel
    let more: () -> Void

    var body: some View {
        let state = model.autocompleteState
        SettingsBlock(symbol: "text.cursor", title: SettingsSpot.autocomplete.title, help: SettingsSpot.autocomplete.help) {
            BlockSwitch(title: SettingsSpot.autocomplete.title, isOn: Binding(get: { state.on }, set: { turn($0) }))
                .disabled(!model.canSwitchAutocomplete || !model.canSave)
        } content: {
            if let reason = state.reason {
                BlockNote(text: reason == .signIn ? tr("要先登录", "Sign in first") : AutocompleteSwitch.words.reason(reason), color: .warningText)
                if reason == .signIn { Button(tr("登录", "Sign In"), action: more).controlSize(.small).fixedSize() }
            } else {
                BlockNote(text: destination, whole: true)
            }
            BlockMore(title: SettingsSpot.autocomplete.title, open: more)
        }
    }

    private func turn(_ on: Bool) {
        if on, model.autocompleteState.reason != nil { more() } else { model.switchAutocomplete(on) }
    }

    private var destination: String {
        guard Autocomplete.sendsMessages(model.config) else { return AutocompleteSwitch.words.destinationLines(model.config).prefix(1).joined() }
        let name = Provider.hosted.displayName
        return tr("每次停顿把光标附近的文字和聊天里最近几条消息发给 \(name)", "Each pause sends the text near the caret, and a chat's last messages, to \(name)")
    }
}

struct VoiceBlock: View {
    @ObservedObject var model: SettingsModel
    let more: () -> Void
    @State private var fnKeyAction = FnKeyAction.nothing

    var body: some View {
        SettingsBlock(symbol: "mic", title: SettingsSpot.voiceInput.title, help: SettingsSpot.voiceInput.help) {
            BlockSwitch(title: SettingsSpot.voiceInput.title, isOn: $model.config.voiceInput).disabled(!model.canSave)
        } content: {
            if model.config.voiceInput, VoiceInput.isSupported { nextStep } else { standing }
            BlockMore(title: SettingsSpot.voiceInput.title, open: more)
        }
        .onAppear { fnKeyAction = VoiceInput.fnKeyAction }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { _ in
            fnKeyAction = VoiceInput.fnKeyAction
        }
    }

    private var standing: some View {
        BlockNote(text: VoiceInputText.standing)
    }

    @ViewBuilder private var nextStep: some View {
        let languages = [Language.chinese, .english]
        if let error = model.voiceError {
            BlockNote(text: error, color: .errorText)
        } else if let progress = languages.compactMap({ model.modelProgress[$0] }).min() {
            BlockNote(text: tr("正在下载语音模型", "Downloading the speech model"))
            ProgressView(value: progress).frame(width: 60)
        } else if let missing = languages.first(where: { model.installedModels[$0] == false }) {
            BlockNote(text: tr("还差\(missing.displayName)语音模型", "\(UIText.name(missing)) speech model needed"), color: .warningText)
            Button(tr("下载", "Download")) { model.downloadModel(missing) }.fixedSize()
        } else if model.microphone != .granted {
            BlockNote(text: tr("还不能用麦克风", "The microphone isn't allowed yet"), color: .warningText)
            Button(tr("允许", "Allow")) { model.microphoneAction() }.fixedSize()
        } else if let advice = VoiceInputText.short(fnKeyAction) {
            BlockNote(text: advice, color: .warningText, whole: true)
        } else {
            standing
        }
    }
}

struct ClipboardBlock: View {
    @ObservedObject var model: SettingsModel
    let more: () -> Void
    @State private var access = ClipboardHistoryShared.access

    var body: some View {
        let title = SettingsSpot.clipboardHistory.title
        SettingsBlock(symbol: "doc.on.clipboard", title: title, help: SettingsSpot.clipboardHistory.help) {
            BlockSwitch(title: title, isOn: Binding(get: { model.config.clipboardHistoryOn }, set: { model.setClipboardHistory($0) }))
                .disabled(!model.canSave)
        } content: {
            if model.config.clipboardHistoryOn, access != .allowed {
                BlockNote(text: tr("没在记录：还没允许粘贴", "Not recording: pasting isn't allowed yet"), color: .warningText)
            } else {
                BlockNote(text: tr("只存在这台 Mac 上", "Kept on this Mac only"))
            }
            BlockMore(title: title, open: more)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).receive(on: RunLoop.main)) { _ in
            access = ClipboardHistoryShared.access
        }
    }
}
