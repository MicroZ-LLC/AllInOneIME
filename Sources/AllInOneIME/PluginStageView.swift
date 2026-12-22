import AllInOneIMECore
import SwiftUI

struct PluginStageView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var stage: PluginStageModel
    let shown: PluginStage
    let icon: IconToken
    let plugin: InstalledPlugin?
    var fieldFocused: FocusState<PluginLibraryPage.Focus?>.Binding
    let install: () -> Void
    let remove: (InstalledPlugin) -> Void
    @State private var settings = PluginLibraryPage.shownForImage.settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: PluginShelf.Item { shown.item }
    private var trigger: String { model.config.commandTrigger }
    private var name: String { trigger + item.id }

    static var needsNewerApp: String { tr("要更新版的 AllInOneIME", "Needs a newer AllInOneIME") }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 24) {
                who.frame(width: 140, alignment: .leading)
                right.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .frame(minHeight: 176)
            Divider().padding(.horizontal, 12)
            facts.font(.subheadline).foregroundStyle(Color.quietText).padding(.horizontal, 14).padding(.vertical, 9)
        }
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onChange(of: item.id) { settings = false }
        .confirmationDialog(CommandTrial.confirmation(model.config), isPresented: $stage.asksBeforeAI, titleVisibility: .visible) {
            Button(tr("运行", "Run")) { stage.send() }
            Button(tr("取消", "Cancel"), role: .cancel) {}
        }
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: 6) {
            LightTile(icon, size: 56)
            Text(item.title).font(.title3.bold()).lineLimit(2)
            Text(name).foregroundStyle(Color.quietText).lineLimit(1)
            action.padding(.top, 4)
        }
    }

    @ViewBuilder private var action: some View {
        if model.installingPlugin == item.id {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(tr("正在安装…", "Installing…"))
            }
            .frame(height: 28)
        } else {
            switch item.state {
            case .available: installButton(failure == nil ? tr("安装", "Install") : tr("重试", "Retry"))
            case .update: installButton(failure == nil ? tr("更新", "Update") : tr("重试", "Retry"))
            case .installed: Label(tr("已安装", "Installed"), systemImage: "checkmark").foregroundStyle(Color.quietText).frame(height: 28)
            case .local: Text(tr("本地插件", "Local plugin")).foregroundStyle(Color.quietText).frame(height: 28)
            case .unsupported: Text(Self.needsNewerApp).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
            }
            if let plugin {
                Button(tr("移除…", "Remove…")) { remove(plugin) }.buttonStyle(.link).disabled(!model.canSave)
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

    private var right: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let plugin, plugin.hasSettings {
                Picker("", selection: $settings) {
                    Text(tr("试试看", "Try It")).tag(false)
                    Text(tr("设置", "Settings")).tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if settings, let plugin, plugin.hasSettings {
                ScrollView { PluginCompletionsView(model: model, plugin: plugin).padding(.trailing, 10) }
                    .frame(height: 150).disabled(!model.canSave)
            } else {
                switch shown.mode {
                case .demo: demo
                case .trial: trial
                case .linkPreview: linkPreview
                }
            }
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private var demo: some View {
        if item.samples.isEmpty {
            summary
            caption(tr("安装后可以在这里自己打字试。", "Once it's installed, you can try it here."))
        } else {
            TimelineView(.animation(minimumInterval: 0.08, paused: reduceMotion)) { context in
                let seconds = max(0, context.date.timeIntervalSince(started))
                let frame = PluginStage.demoFrame(item.samples, at: seconds, reduceMotion: reduceMotion)
                StagePanel(result: frame.result, note: nil) {
                    HStack {
                        Text(name + " " + frame.typed).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(tr("示例", "Sample")).font(.caption).foregroundStyle(Color.quietText)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("演示：", "Demo: ") + item.samples.map { name + " " + $0.typed + ($0.result.map { " → " + $0 } ?? "") }
                .joined(separator: tr("；", "; ")))
            .task(id: item.id) { started = Date() }
            caption(tr("演示。安装后可以在这里自己打字试。", "A demo. Once it's installed, you can try it here yourself."))
        }
    }

    @State private var started = Date()

    private var summary: some View {
        Text(PanelPresenter.withTrigger(item.summary, trigger)).font(.title3).fixedSize(horizontal: false, vertical: true)
    }

    private var trial: some View {
        VStack(alignment: .leading, spacing: 10) {
            StagePanel(result: shown.result, note: shown.error, running: shown.running) { field(send: !item.runsAsYouType) }
            caption(item.runsAsYouType ? tr("真的在运行，结果不会插入到别处。", "It really runs; nothing is inserted anywhere.")
                        : tr("按 ⏎ 才会发出，结果不会插入到别处。", "Sent only when you press ⏎; nothing is inserted anywhere."))
            examples
        }
    }

    private var linkPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            let url = shown.typed.isEmpty ? nil : LinkTemplate.url(plugin?.manifest.url ?? "", input: shown.typed)
            StagePanel(result: url.map { tr("会打开 \($0.absoluteString)", "Would open \($0.absoluteString)") }, note: nil) { field(send: false) }
            caption(tr("只告诉你会打开什么，不会真的打开。", "It only says what it would open; nothing opens."))
            examples
        }
    }

    private func field(send: Bool) -> some View {
        HStack(spacing: 5) {
            Text(name)
            TextField("", text: Binding(get: { stage.typed }, set: { stage.typed = $0 }), prompt: Text(prompt))
                .textFieldStyle(.plain).labelsHidden()
                .focused(fieldFocused, equals: .field)
                .onSubmit { stage.submit() }
                .accessibilityLabel(model.triggered(tr("试试 @\(UIText.verbatim(item.id))", "Try @\(UIText.verbatim(item.id))")))
            if send {
                Button { stage.submit() } label: { Text("⏎").font(.caption) }
                    .buttonStyle(.borderless).disabled(shown.typed.isEmpty)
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
                    .accessibilityLabel(tr("例子：", "Example: ") + sample.typed)
                }
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }

    private var facts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                goesTo.fixedSize()
                Spacer(minLength: 0)
                Text(origin).fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                goesTo.fixedSize(horizontal: false, vertical: true)
                Text(origin).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var goesTo: some View {
        Label(contacts, systemImage: item.type == .script && item.hosts.isEmpty ? "lock" : item.type == .prompt ? "sparkles" : "network")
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

private struct StagePanel<Field: View>: View {
    let result: String?
    let note: String?
    var running = false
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
                Text("1").font(.caption.bold()).opacity(0.85).accessibilityHidden(true)
                Text(result).lineLimit(3).truncationMode(.tail).textSelection(.enabled)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color(nsColor: .selectedContentBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else if running {
            ProgressView().controlSize(.small).padding(.horizontal, 10)
        } else if let note {
            Text(note).font(.subheadline).foregroundStyle(Color.quietText).padding(.horizontal, 5).fixedSize(horizontal: false, vertical: true)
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
