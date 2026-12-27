import AllInOneIMECore
import SwiftUI

struct PrivacySection: View {
    @ObservedObject var model: SettingsModel
    @FocusState private var wordsFocused: Bool
    @State private var nameField: String?
    @FocusState private var nameFocused: Bool

    var body: some View {
        Section {
            let hiding = model.config.redaction.enabled
            Toggle(isOn: $model.config.redaction.enabled) {
                titled(.hideSensitive)
            }
            .settingsRow(.hideSensitive, standingIn: hiding ? [] : [.wordsToHide], shown: model.spot)
            if hiding {
                ForEach(Self.kinds, id: \.title) { kind in
                    if !model.config.redaction[keyPath: kind.path] {
                        RestoreDefaultRow(
                            title: kind.title + tr("：不隐藏", ": not hidden"),
                            note: tr("默认会隐藏。", "Hidden by default.")
                        ) {
                            model.config.redaction[keyPath: kind.path] = true
                        }
                    }
                }
                LabeledContent {
                    TextField(
                        "", text: Binding(get: { model.wordsField }, set: { model.editWords($0) }),
                        prompt: Text(tr("项目代号、名字…，用逗号分开", "A codename, a name…, separated by commas"))
                    )
                    .focused($wordsFocused)
                    .onSubmit(model.commitWords)
                    .onChange(of: wordsFocused) { if !wordsFocused { model.commitWords() } }
                    .frame(minWidth: 240)
                } label: {
                    titled(.wordsToHide)
                }
                .settingsRow(.wordsToHide, shown: model.spot)
            }
        } header: {
            SectionTitle(tr("发给 AI 的内容", "What Goes to the AI"), icon: SettingsPage.privacy.icon)
        } footer: {
            Text(
                model.triggered(
                    tr(
                        "只用于发给你的 AI 服务的请求；@agent、从网站取数据或打开网站的插件（@stock、@x）和脚本扩展照原样发送文字。",
                        "Applies to requests to your AI service; @agent, plugins that fetch from or open a website (@stock, @x) and script extensions send text as typed."
                    ))
            )
            .font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!model.canSave)
        .onAppear { if !model.wordsEdited { model.showWords(model.config.redaction.customWords) } }
        .onDisappear(perform: model.commitWords)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification).receive(on: RunLoop.main)) { _ in
            model.commitWords()
        }
        .onChange(of: model.config.redaction.customWords) {
            if !model.wordsEdited { model.showWords(model.config.redaction.customWords) }
        }
        .onChange(of: model.config.redaction) { model.save() }
        Section {
            AppsWithoutAISection(model: model)
        }
        .disabled(!model.canSave)
        Section {
            Toggle(isOn: $model.config.agentPageContext) {
                VStack(alignment: .leading, spacing: 2) {
                    titled(.pageContext)
                    if model.autocompleteState.on, Autocomplete.sendsMessages(model.config) {
                        Text(
                            tr(
                                "续写打开时，每次停顿还会发送聊天 App 里最近的几条消息，包括别人发的。关掉这个开关就不发。",
                                "While autocomplete is on, each pause also sends a chat app's last messages, other people's included. Turn this off to stop that."
                            )
                        )
                        .font(.callout).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .settingsRow(.pageContext, shown: model.spot)
            TextField(
                text: Binding(get: { nameField ?? model.config.yourName }, set: { nameField = $0 }),
                prompt: Text(tr("例如：张伟, zhangwei", "e.g. Alex Chen, alexc"))
            ) {
                titled(
                    tr("你的名字", "Your name"),
                    tr(
                        "读眼前的内容时用来分清哪些消息是你发的，回复和总结才不会弄反。只随带上眼前内容的请求发送；不填就不发。",
                        "Tells the AI which messages in the window are yours. Sent only with a request that takes the window; empty sends nothing."
                    ))
            }
            .focused($nameFocused)
            .onSubmit(commitName)
            .onChange(of: nameFocused) { if !nameFocused { commitName() } }
            Toggle(isOn: $model.config.learnsEnglishWords) {
                titled(.learnEnglishWords)
            }
            .settingsRow(.learnEnglishWords, shown: model.spot)
            LearnedRow(model: model)
        } header: {
            SectionTitle(tr("记住和学习", "Remembered and Learned"), icon: SettingsPage.privacy.icon)
        }
        .disabled(!model.canSave)
        .onChange(of: model.config.learnsEnglishWords) { model.save() }
        .onDisappear(perform: commitName)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification).receive(on: RunLoop.main)) { _ in
            commitName()
        }
        Section {
            Toggle(isOn: $model.config.sendsInstallID) {
                titled(.installID)
            }
            .settingsRow(.installID, shown: model.spot)
        } header: {
            SectionTitle(tr("发给 allinoneime.com 的内容", "What Goes to allinoneime.com"), icon: SettingsPage.privacy.icon)
        }
        .disabled(!model.canSave)
        .onChange(of: model.config.sendsInstallID) {
            model.save()
            if !model.config.sendsInstallID { UpdateController.shared.forgetInstallID() }
        }
    }

    private func commitName() {
        guard let name = nameField else { return }
        nameField = nil
        guard name != model.config.yourName else { return }
        model.config.yourName = name
        model.save()
    }

    static var kinds: [(title: String, path: WritableKeyPath<RedactionSettings, Bool>)] {
        [
            (tr("邮箱地址", "Email addresses"), \.emails), (tr("电话号码", "Phone numbers"), \.phones),
            (tr("银行卡号", "Payment card numbers"), \.cards), (tr("API 密钥和令牌", "API keys and tokens"), \.keys),
            (tr("IP 地址", "IP addresses"), \.ips),
        ]
    }
}

enum RedactionPanel {
    static func hiddenLine(_ count: Int) -> String { PanelRedaction.hiddenLine(count, language: UIText.language) }

    static var changed: String { PanelRedaction.changed(language: UIText.language) }

    static func annotate(_ model: inout PanelModel, choices: [Composer.Choice], hidden: Int, phase: Composer.Phase) {
        PanelRedaction.annotate(&model, choices: choices, hidden: hidden, phase: phase, language: UIText.language)
    }
}
