import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct ScriptMakerSheet: View {
    @ObservedObject var maker: ScriptMakerModel
    let trigger: String
    let byHand: () -> Void
    let installed: (InstalledPlugin) -> Void
    @State private var showsCode = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(maker.editing.map { tr("改 \(trigger)\($0.draft.name)", "Change \(trigger)\($0.draft.name)") } ?? AddCommand.title)
                .font(.headline)
            content
            if let problem = maker.cannotWrite ?? maker.problem { ErrorLine(problem).textSelection(.enabled) }
            Spacer(minLength: 0)
            buttons
        }
        .padding(20)
        .frame(width: 480)
        .frame(minHeight: 260)
        .onDisappear { maker.stop() }
    }

    @ViewBuilder private var content: some View {
        switch maker.phase {
        case .asking: if maker.editing == nil { form } else { changeForm }
        case let .working(step): working(step)
        case let .network(draft): network(draft)
        case let .ready(ready), let .installing(ready): card(ready)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            field(tr("想要什么", "What you want"), text: $maker.wish,
                  prompt: tr("比如：把口语时间写成正式的会议时间", "e.g. Turn a casual time into a proper meeting time"), lines: 2...4)
            HStack(alignment: .top, spacing: 12) {
                field(tr("我会打", "I type"), text: $maker.typed, prompt: tr("周三下午3点", "wed 3pm"), lines: 1...3)
                field(tr("想得到", "I get"), text: $maker.wanted, prompt: "2027-01-06 15:00", lines: 1...3)
            }
            if maker.cannotWrite == nil {
                note(tr("这几句会发给 \(service) 来写脚本。写好后在这台 Mac 上运行，不再用 AI。",
                        "These go to \(service) to write the script. Once written, it runs on this Mac without AI."))
            }
        }
    }

    private var service: String { maker.provider == .hosted ? maker.provider.displayName : UIText.name(maker.provider) }

    private var changeForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            changeField
            if maker.cannotWrite == nil {
                note(tr("这句话、原来的例子和脚本会发给 \(service)。",
                        "This, your first example and the script go to \(service)."))
            }
        }
    }

    private var changeField: some View {
        field(tr("想改哪里，直接说", "Say what to change"), text: $maker.change,
              prompt: tr("比如：后面加上「北京时间」", "e.g. Add “Beijing time” at the end"), lines: 1...3)
    }

    private func field(_ title: String, text: Binding<String>, prompt: String, lines: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            TextField(title, text: text, prompt: Text(prompt), axis: .vertical)
                .lineLimit(lines).textFieldStyle(.plain).labelsHidden()
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.separator))
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }

    private func working(_ step: ScriptMaker.Step) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(Self.title(step))
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .accessibilityElement(children: .combine)
    }

    private static var changeIt: String { tr("让 AI 改", "Let AI Change It") }

    static func title(_ step: ScriptMaker.Step) -> String {
        switch step {
        case .writing: tr("AI 正在写…", "The AI is writing…")
        case .trying: tr("用你的例子试…", "Trying your example…")
        case .fixing: tr("还不对，AI 正在改…", "Not right yet, the AI is fixing it…")
        }
    }

    private func network(_ draft: ScriptDraft) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(tr("这个脚本要连：", "This script connects to:"), systemImage: "network").font(.body.weight(.medium))
            ForEach(draft.hosts, id: \.self) { Text($0).font(.body.monospaced()).textSelection(.enabled).padding(.leading, 26) }
            note(tr("只能连这些网站，你在命令后面打的内容可能会发给它们。允许之前，它不会联网，也不会运行。",
                    "It can reach only these sites, and what you type after the command may be sent to them. Until you allow it, it neither connects nor runs."))
            code(draft)
        }
    }

    private func card(_ ready: ScriptMaker.Ready) -> some View {
        let manifest = ready.draft.manifest
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                LightTile(icon(of: manifest), size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(trigger + ready.draft.name).font(.body.weight(.semibold))
                    if let summary = manifest.summary { Text(summary.text(chinese: UIText.chinese)).foregroundStyle(Color.quietText) }
                }
            }
            StageFacts(symbol: ready.draft.hosts.isEmpty ? "lock" : "network", left: Self.reach(ready.draft.hosts), right: "")
            trials(ready)
            code(ready.draft)
            changeRow
        }
        .disabled(maker.isWorking)
    }

    private func icon(of manifest: PluginManifest) -> IconToken {
        IconToken.plugin(InstalledPlugin(manifest: manifest, directory: PluginStore.directory, isLocal: true))
    }

    static func reach(_ hosts: [String]) -> String {
        hosts.isEmpty
            ? tr("不联网，只在这台 Mac 上运行", "No network: it stays on this Mac")
            : tr("只连 \(hosts.joined(separator: "、"))", "Connects only to \(hosts.joined(separator: ", "))")
    }

    @ViewBuilder private func trials(_ ready: ScriptMaker.Ready) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(([ready.example] + ready.others).enumerated()), id: \.offset) { _, trial in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(trial.typed).foregroundStyle(Color.quietText).lineLimit(2)
                    Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(Color.quietText).accessibilityHidden(true)
                    Text(trial.result).lineLimit(4).textSelection(.enabled)
                }
            }
            if !ready.matches {
                note(tr("和你给的例子不完全一样。看看结果对不对。", "Not exactly your example. Check that the result is right."))
            }
        }
    }

    private func code(_ draft: ScriptDraft) -> some View {
        DisclosureGroup(tr("看代码", "Show Code"), isExpanded: $showsCode) {
            ScrollView {
                Text(draft.source).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 150)
        }
    }

    private var changeRow: some View {
        HStack(alignment: .bottom) {
            changeField
            Button(Self.changeIt) { maker.ask() }.controlSize(.large).disabled(!maker.canAsk).keyboardShortcut(maker.canAsk ? .defaultAction : nil)
        }
    }

    private var buttons: some View {
        HStack {
            if maker.editing == nil, maker.phase == .asking { Button(tr("也可以自己填写…", "Fill It In Yourself…"), action: byHand).buttonStyle(.link) }
            Spacer()
            switch maker.phase {
            case .asking:
                cancel(tr("取消", "Cancel")) { dismiss() }
                main(maker.editing == nil ? tr("让 AI 写", "Let AI Write It") : Self.changeIt) { maker.ask() }.disabled(!maker.canAsk)
            case .working:
                cancel(tr("停下", "Stop")) { maker.stop() }
            case .network:
                cancel(tr("不允许", "Don't Allow")) { maker.refuse() }
                main(tr("允许并试一次", "Allow and Try It")) { maker.allow() }
            case .ready, .installing:
                cancel(tr("取消", "Cancel")) { dismiss() }
                Button(maker.editing == nil ? tr("安装", "Install") : tr("用这版", "Use This Version")) {
                    maker.install { plugin in
                        installed(plugin)
                        dismiss()
                    }
                }
                .keyboardShortcut(maker.canAsk ? nil : .defaultAction).disabled(maker.isWorking)
            }
        }
    }

    private func cancel(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).keyboardShortcut(.cancelAction)
    }

    private func main(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).keyboardShortcut(.defaultAction)
    }
}

struct ScriptMakerSheets: ViewModifier {
    @ObservedObject var model: SettingsModel
    @Binding var maker: ScriptMakerModel?
    let byHand: () -> Void
    let installed: (InstalledPlugin) -> Void
    @State private var goesByHand = false

    func body(content: Content) -> some View {
        content.sheet(item: $maker, onDismiss: openByHand) { maker in
            ScriptMakerSheet(maker: maker, trigger: model.config.commandPrefix) {
                goesByHand = true
                self.maker = nil
            } installed: { plugin in
                model.tookScript(plugin) { installed(plugin) }
            }
        }
    }

    private func openByHand() {
        guard goesByHand else { return }
        goesByHand = false
        byHand()
    }
}

struct ChangeScriptButton: View {
    let plugin: InstalledPlugin
    let change: (MadeScripts.Made) -> Void
    @State private var made: MadeScripts.Made?

    var body: some View {
        Group { if let made { Button(tr("改一改…", "Change…")) { change(made) } } }
            .task(id: plugin) { made = await Self.read(plugin) }
    }

    private nonisolated static func read(_ plugin: InstalledPlugin) async -> MadeScripts.Made? { MadeScripts().made(plugin) }
}
