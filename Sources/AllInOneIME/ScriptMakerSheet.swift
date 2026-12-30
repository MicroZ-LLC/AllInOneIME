import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct ScriptMakerSheet: View {
    @ObservedObject var maker: ScriptMakerModel
    let trigger: String
    let byHand: () -> Void
    let installed: (InstalledPlugin) -> Void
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
        .frame(width: 760)
        .frame(minHeight: 460)
        .onAppear { maker.opened() }
        .onDisappear { maker.closed() }
    }

    @ViewBuilder private var content: some View {
        switch maker.phase {
        case .asking: form.frame(width: 440).frame(maxWidth: .infinity, minHeight: 340)
        case let .network(draft): network(draft)
        case .working, .ready, .installing: ScriptPlayground(maker: maker, trigger: trigger, service: service)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScriptField(title: tr("想要什么", "What you want"), text: $maker.wish,
                        prompt: tr("比如：把口语时间写成正式的会议时间", "e.g. Turn a casual time into a proper meeting time"), lines: 2...4)
            HStack(alignment: .top, spacing: 12) {
                ScriptField(title: tr("我会打", "I type"), text: $maker.typed, prompt: tr("周三下午3点", "wed 3pm"), lines: 1...3)
                ScriptField(title: tr("想得到", "I get"), text: $maker.wanted, prompt: "2027-01-06 15:00", lines: 1...3)
            }
            if maker.cannotWrite == nil {
                ScriptNote(tr("这几句会发给 \(service) 来写脚本。写好后在这台 Mac 上运行，不再用 AI。",
                        "These go to \(service) to write the script. Once written, it runs on this Mac without AI."))
            }
        }
    }

    private var service: String { maker.provider == .hosted ? maker.provider.displayName : UIText.name(maker.provider) }

    static var changeIt: String { tr("让 AI 改", "Let AI Change It") }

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
            ScriptNote(tr("只能连这些网站，你在命令后面打的内容可能会发给它们。允许之前，它不会联网，也不会运行。",
                    "It can reach only these sites, and what you type after the command may be sent to them. Until you allow it, it neither connects nor runs."))
            ScriptCode(draft: draft)
        }
    }

    private var buttons: some View {
        HStack {
            if maker.editing == nil, maker.phase == .asking { Button(tr("也可以自己填写…", "Fill It In Yourself…"), action: byHand).buttonStyle(.link) }
            Spacer()
            switch maker.phase {
            case .asking:
                cancel(tr("取消", "Cancel")) { dismiss() }
                main(tr("让 AI 写", "Let AI Write It")) { maker.ask() }.disabled(!maker.canAsk)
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
                .buttonStyle(.borderedProminent).disabled(!maker.canInstall)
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
