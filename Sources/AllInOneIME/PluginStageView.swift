import AllInOneIMECore
import SwiftUI

struct PluginStageView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var stage: PluginStageModel
    let shown: PluginStage
    let icon: IconToken
    let plugin: InstalledPlugin?
    let everyItem: [PluginShelf.Item]
    let compact: Bool
    var fieldFocused: FocusState<PluginLibraryPage.Focus?>.Binding
    let install: () -> Void
    let remove: (InstalledPlugin) -> Void
    @State private var settings = PluginLibraryPage.shownForImage.settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: PluginShelf.Item { shown.item }
    private var trigger: String { model.config.commandTrigger }
    private var name: String { trigger + item.id }

    static var needsNewerApp: String { tr("要更新版的 AllInOneIME", "Needs a newer AllInOneIME") }

    private var padding: CGFloat { compact ? 12 : 18 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: compact ? 16 : 24) {
                who.frame(width: compact ? 124 : 140, alignment: .leading).frame(maxHeight: .infinity, alignment: .top)
                right.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(padding)
            .frame(height: compact ? 184 : 224)
            Divider().padding(.horizontal, 12)
            ZStack(alignment: .topLeading) {
                ForEach(everyItem) { other in PluginFacts(item: other, model: model).hidden().accessibilityHidden(true) }
                PluginFacts(item: item, model: model)
            }
            .padding(.horizontal, padding).padding(.vertical, compact ? 6 : 9)
        }
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onChange(of: item.id) { settings = false }
        .confirmationDialog(CommandTrial.confirmation(model.config), isPresented: $stage.asksBeforeAI, titleVisibility: .visible) {
            Button(tr("运行", "Run")) { stage.send() }
            Button(tr("取消", "Cancel"), role: .cancel) {}
        }
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            LightTile(icon, size: compact ? 40 : 56).padding(.bottom, 2)
            Text(item.title).font(compact ? .headline : .title3.bold()).lineLimit(2).help(item.title)
            Text(name).foregroundStyle(Color.quietText).lineLimit(1)
            Spacer(minLength: 0)
            state.frame(height: 28).padding(.bottom, 4)
            Button(tr("移除…", "Remove…")) { if let plugin { remove(plugin) } }
                .buttonStyle(.bordered).controlSize(.small).disabled(!model.canSave)
                .opacity(plugin == nil ? 0 : 1).disabled(plugin == nil).accessibilityHidden(plugin == nil)
        }
    }

    @ViewBuilder private var state: some View {
        if model.installingPlugin == item.id {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(tr("正在安装…", "Installing…"))
            }
        } else {
            switch item.state {
            case .available: installButton(failure == nil ? tr("安装", "Install") : tr("重试", "Retry"))
            case .update: installButton(failure == nil ? tr("更新", "Update") : tr("重试", "Retry"))
            case .installed: Label(tr("已安装", "Installed"), systemImage: "checkmark").foregroundStyle(Color.quietText)
            case .local: Text(tr("本地插件", "Local plugin")).foregroundStyle(Color.quietText)
            case .unsupported: Text(Self.needsNewerApp).font(.subheadline).foregroundStyle(Color.quietText).lineLimit(2)
            }
        }
    }

    private func installButton(_ title: String) -> some View {
        Button(action: install) { Text(title).padding(.horizontal, 6) }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
            .disabled(model.installingPlugin != nil || !model.canSave)
            .accessibilityLabel(title + " " + item.title)
    }

    private var failure: String? { model.installError.flatMap { $0.plugin == item.id ? $0.message : nil } }

    private var showsSettings: Bool { settings && plugin?.hasSettings == true }

    private var right: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Picker("", selection: $settings) {
                Text(tr("试试看", "Try it", key: "pluginLibrary.tryIt")).tag(false)
                Text(tr("设置", "Settings")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().frame(height: 22)
            .opacity(plugin?.hasSettings == true ? 1 : 0).disabled(plugin?.hasSettings != true).accessibilityHidden(plugin?.hasSettings != true)
            if showsSettings, let plugin {
                ScrollView { PluginCompletionsView(model: model, plugin: plugin).padding(.vertical, 4).padding(.trailing, 10) }
                    .disabled(!model.canSave)
            } else {
                switch shown.mode {
                case .demo: demo
                case .trial: trial
                case .linkPreview: linkPreview
                }
            }
        }
    }

    @ViewBuilder private func notes(_ text: String) -> some View {
        if let failure {
            ErrorLine(failure).textSelection(.enabled).lineLimit(3).help(failure)
        } else {
            Text(text).font(.subheadline).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
            if shown.mode != .demo { examples }
        }
    }

    @ViewBuilder private var demo: some View {
        if item.samples.isEmpty {
            summary
            notes(tr("安装后可以在这里自己打字试。", "Once it's installed, you can try it here."))
        } else {
            TimelineView(.animation(minimumInterval: 0.08, paused: reduceMotion)) { context in
                let seconds = max(0, context.date.timeIntervalSince(started))
                let frame = PluginStage.demoFrame(item.samples, at: seconds, reduceMotion: reduceMotion)
                StagePanel(result: frame.result, error: nil, lines: lines) {
                    HStack {
                        Text(name + " " + frame.typed).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(tr("示例", "Example", key: "pluginLibrary.example")).font(.caption).foregroundStyle(Color.quietText)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("示例：", "Example: ") + item.samples.map { name + " " + $0.typed + ($0.result.map { " → " + $0 } ?? "") }
                .joined(separator: tr("；", "; ")))
            .task(id: item.id) { started = Date() }
            notes(tr("示例。安装后可以在这里自己打字试。", "An example. Once it's installed, you can try it here."))
        }
    }

    @State private var started = Date()

    private var summary: some View {
        Text(PanelPresenter.withTrigger(item.summary, trigger)).font(.title3).fixedSize(horizontal: false, vertical: true)
    }

    private var lines: Int { compact ? 2 : 3 }

    @ViewBuilder private var trial: some View {
        StagePanel(result: shown.result, error: shown.error, running: shown.running, lines: lines) { field(send: !item.runsAsYouType) }
        notes(item.runsAsYouType ? tr("这里会真的运行；结果只显示在这里。", "This runs for real. The result shows only here.")
                : tr("按 ⏎ 才会发出；结果只显示在这里。", "Sent only when you press ⏎. The result shows only here."))
    }

    @ViewBuilder private var linkPreview: some View {
        let url = shown.typed.isEmpty ? nil : LinkTemplate.url(plugin?.manifest.url ?? "", input: shown.typed)
        StagePanel(result: url.map { tr("会打开 \($0.absoluteString)", "Would open \($0.absoluteString)") }, error: nil, lines: lines) { field(send: false) }
        notes(tr("只告诉你会打开什么，不会真的打开。", "It only says what it would open; nothing opens."))
    }

    private func field(send: Bool) -> some View {
        HStack(spacing: 5) {
            Text(name)
            TextField("", text: Binding(get: { stage.typed }, set: { stage.typed = $0 }))
                .textFieldStyle(.plain).labelsHidden().quietPrompt(prompt, shown: stage.typed.isEmpty)
                .focused(fieldFocused, equals: .field)
                .onSubmit { stage.submit() }
                .accessibilityLabel(model.triggered(tr("试试 @\(UIText.verbatim(item.id))", "Try @\(UIText.verbatim(item.id))")))
            if send {
                Button { stage.submit() } label: { Text("⏎").font(.callout).foregroundStyle(Color.quietText) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("运行", "Run"))
            }
        }
    }

    private var prompt: String { item.samples.first?.typed ?? tr("在这里打字", "Type here") }

    @ViewBuilder private var examples: some View {
        if !item.samples.isEmpty {
            HStack(spacing: 6) {
                ForEach(item.samples, id: \.typed) { sample in
                    Button(sample.typed) {
                        stage.typed = sample.typed
                        fieldFocused.wrappedValue = .field
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small).lineLimit(1)
                    .accessibilityLabel(tr("示例：", "Example: ") + sample.typed)
                }
            }
        }
    }
}

private struct PluginFacts: View {
    let item: PluginShelf.Item
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).frame(width: 16).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(contacts).fixedSize()
                    Spacer(minLength: 0)
                    Text(origin).fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(contacts).fixedSize(horizontal: false, vertical: true)
                    Text(origin).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.subheadline).foregroundStyle(Color.quietText)
    }

    private var symbol: String {
        switch item.type {
        case .prompt: return "sparkles"
        case .link: return "network"
        case .script: return item.hosts.isEmpty ? "lock" : "network"
        }
    }

    private var contacts: String {
        let (hosts, id) = (UIText.verbatim(item.hosts.joined(separator: ", ")), UIText.verbatim(item.id))
        switch item.type {
        case .prompt: return tr("AI 指令，发给你选的 AI 服务", "An AI instruction, sent to your AI provider")
        case .link: return model.triggered(tr("@\(id) 后面的内容会在浏览器里打开 \(hosts)", "Opens what you type after @\(id) at \(hosts) in the browser"))
        case .script:
            return hosts.isEmpty ? tr("不联网，只在这台 Mac 上运行", "No network: it stays on this Mac")
                : model.triggered(tr("@\(id) 后面输入的内容会发到 \(hosts)", "What you type after @\(id) goes to \(hosts)"))
        }
    }

    private var origin: String {
        let version = if case let .update(to) = item.state { item.version == to ? to : item.version + " → " + to } else { item.version }
        let review = item.state == .local ? tr("你自己的，未经审核", "your own, not reviewed") : tr("经过审核和签名", "reviewed and signed")
        return [version, item.author, review].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct ErrorLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorText).font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct StagePanel<Field: View>: View {
    let result: String?
    let error: String?
    var running = false
    let lines: Int
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            field.padding(.horizontal, 10).padding(.top, 8)
            row.frame(minHeight: 30).padding([.horizontal, .bottom], 5)
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
    }

    @ViewBuilder private var row: some View {
        if let result {
            HStack(spacing: 8) {
                Text("1").font(.caption.bold()).accessibilityHidden(true)
                Text(result).lineLimit(lines).truncationMode(.tail).textSelection(.enabled).help(result)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color(nsColor: .selectedContentBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else if running {
            ProgressView().controlSize(.small).padding(.horizontal, 10)
        } else if let error {
            ErrorLine(error).lineLimit(lines).textSelection(.enabled).padding(.horizontal, 5).help(error)
        } else {
            Color.clear.frame(height: 30)
        }
    }
}

extension InstalledPlugin {
    var hasSettings: Bool {
        !manifest.completions.isEmpty || !manifest.refusedCompletions.isEmpty || !manifest.preferences.isEmpty
    }
}
