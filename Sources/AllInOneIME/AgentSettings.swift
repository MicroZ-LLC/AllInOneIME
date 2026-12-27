import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct AgentSettingsPage: View {
    @ObservedObject var model: SettingsModel
    @State private var commandLine = ""

    var body: some View {
        Section {
            Picker(selection: $model.config.agent) {
                ForEach(AgentKind.allCases, id: \.self) { kind in
                    Text(title(kind) + (installed(kind) ? "" : tr("（未安装）", " (not installed)"))).tag(kind)
                }
            } label: {
                titled(
                    model.triggered(tr("@agent 交给", "@agent hands it to")),
                    tr("在终端打开它，你打的字是第一句话。", "It opens in Terminal with what you typed as its first message."))
            }
            .settingsRow(.agent, shown: model.spot)
            if model.config.agent == .custom || !installed(model.config.agent) { status(model.config.agent) }
            if model.config.agent == .claude || !model.config.claudeInBackground { claudeSettings }
            if model.config.agent == .custom || !model.config.agentCommand.isEmpty { customSettings }
        } header: {
            SectionTitle(model.triggered(tr("Agent（@agent）", "Agent (@agent)")), icon: CommandIcons.agent)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder private func status(_ kind: AgentKind) -> some View {
        let arguments = kind.terminalArguments(custom: model.config.agentCommand)
        LabeledContent {
            if arguments == nil {
                Text(tr("还没有命令", "No command yet")).foregroundStyle(.secondary)
            } else if installed(kind) {
                Label(tr("已安装", "Installed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Label(tr("未安装", "Not installed"), systemImage: "exclamationmark.circle").foregroundStyle(.orange)
            }
        } label: {
            titled(
                tr("在这台 Mac 上", "On this Mac"),
                arguments.map { tr("在终端里运行：", "Runs in Terminal: ") + CustomCommand.commandLine($0) + tr(" <你打的字>", " <what you typed>") }
                    ?? tr("在下面写上命令。", "Write its command below."))
        }
    }

    @ViewBuilder private var claudeSettings: some View {
        Toggle(isOn: $model.config.claudeInBackground) {
            titled(
                tr("Claude Code 在后台运行，做完通知我", "Claude Code runs in the background and notifies me"),
                model.triggered(
                    tr(
                        "做完弹通知，点通知在终端里接着聊；@tasks 和菜单栏面板列出这些任务。",
                        "A notification says when it's done and opens it in Terminal; @tasks and the menu bar panel list these tasks.")))
        }
    }

    @ViewBuilder private var customSettings: some View {
        TextField(text: $commandLine, prompt: Text(tr("例如 ", "e.g. ") + "muse --")) {
            titled(tr("命令", "Command"), tr("你打的字加在最后，作为最后一个参数。", "What you typed is added as its last argument."))
        }
        .onAppear { commandLine = CustomCommand.commandLine(model.config.agentCommand) }
        .onChange(of: commandLine) {
            guard let argv = CustomCommand.arguments(fromCommandLine: commandLine) else { return }
            if argv != model.config.agentCommand { model.config.agentCommand = argv }
        }
        .onChange(of: model.config.agentCommand) {
            if CustomCommand.arguments(fromCommandLine: commandLine) != model.config.agentCommand {
                commandLine = CustomCommand.commandLine(model.config.agentCommand)
            }
        }
    }

    private func installed(_ kind: AgentKind) -> Bool { AgentAvailability.installed(kind, custom: model.config.agentCommand) }

    private func title(_ kind: AgentKind) -> String {
        guard kind == .custom else { return kind.displayName() }
        return kind.program(custom: model.config.agentCommand) == nil
            ? tr("自定义", "Custom") : tr("自定义：", "Custom: ") + kind.displayName(custom: model.config.agentCommand)
    }
}

@MainActor
enum AgentAvailability {
    private static let programs = ProgramAvailability {
        AllInOneIMEInputController.activeController?.applySettings()
        SettingsWindow.shared.programsFound()
    }

    static func forget() { programs.forget() }

    static func pretend(_ program: String, installed: Bool) { programs.pretend(program, installed: installed) }

    static func installed(_ kind: AgentKind, custom: [String]) -> Bool {
        kind.program(custom: custom).map(installed(program:)) ?? false
    }

    static func installed(program: String) -> Bool {
        programs.installed(program, lookUpOffMain: { ClaudeSessionMac.isInstalled(program) })
    }

    static func installed(app bundleID: String) -> Bool {
        programs.installed(
            "app:" + bundleID, lookUpOffMain: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil })
    }
}
