import AllInOneIMECore
import SwiftUI

struct BuiltinStage: View {
    @ObservedObject var model: SettingsModel
    let command: Command
    let compact: Bool
    let actions: CommandActions

    var body: some View {
        let preset = BuiltinText.preset(of: command, in: model)
        let (title, name) = (BuiltinText.title(of: command), model.config.commandPrefix + BuiltinText.name(of: command, in: model))
        CommandStageFrame(icon: IconToken.command(command), title: title, name: name, compact: compact) {
            if let preset, preset.deleted {
                Text(tr("已移除", "Removed")).foregroundStyle(Color.quietText)
                Button(tr("加回来", "Add Back")) { model.store.setPresetDeleted(preset.preset, false) }
                    .disabled(!model.canSave).accessibilityLabel(tr("加回来", "Add Back") + " " + title)
            } else {
                controls(preset, title)
            }
        } right: {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                StageSummary(BuiltinText.line(on: command, preset, in: model)).lineLimit(3)
                StillExample(name: name, sample: CommandExample.of(command), lines: compact ? 2 : 3)
            }
        } facts: {
            StageFacts(
                symbol: "checkmark.seal", left: tr("自带的命令，不用安装", "Built in, nothing to install"),
                right: tr("AllInOneIME 的一部分", "Part of AllInOneIME"))
        }
    }

    @ViewBuilder private func controls(_ preset: ResolvedPreset?, _ title: String) -> some View {
        if let open = actions.settings(command) {
            let label = preset == nil ? tr("设置…", "Settings…") : tr("编辑…", "Edit…")
            StageMainButton(label, of: title, action: open)
        }
        HStack(spacing: 6) {
            if let preset {
                Button(tr("移除", "Remove")) { model.store.setPresetDeleted(preset.preset, true) }
                    .disabled(!model.canSave).accessibilityLabel(tr("移除", "Remove") + " " + title)
            }
            if command == .translate { Button(tr("语言…", "Languages…"), action: actions.languages) }
        }
        .buttonStyle(.bordered).controlSize(.small)
    }
}

struct AddonStage: View {
    @ObservedObject var model: SettingsModel
    let addon: Addon
    let compact: Bool
    let remove: () -> Void

    var body: some View {
        let command = addon.command
        let (title, name) = (BuiltinText.title(of: command), model.config.commandPrefix + command.name)
        CommandStageFrame(icon: IconToken.command(command), title: title, name: name, compact: compact) {
            if model.config.hasAddon(addon.id) {
                InstalledMark().frame(height: 28)
                Button(tr("移除…", "Remove…"), action: remove).buttonStyle(.bordered).controlSize(.small).disabled(!model.canSave)
                    .accessibilityLabel(tr("移除…", "Remove…") + " " + title)
            } else {
                StageMainButton(tr("安装", "Install"), of: title) { model.setAddon(addon.id, installed: true) }.disabled(!model.canSave)
            }
        } right: {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                StageSummary(BuiltinText.line(on: command, nil, in: model)).lineLimit(3)
                StillExample(name: name, sample: CommandExample.of(command), lines: compact ? 2 : 3)
            }
        } facts: {
            StageFacts(symbol: "info.circle", left: addon.notice, right: tr("AllInOneIME · 应用的一部分", "AllInOneIME · part of the app"))
        }
    }
}

struct ReasonStage<Remove: View>: View {
    let title: String
    let name: String
    let reason: String
    let compact: Bool
    @ViewBuilder let remove: Remove

    var body: some View {
        CommandStageFrame(icon: Self.icon, title: title, name: name, compact: compact) {
            remove.buttonStyle(.bordered).controlSize(.small)
        } right: {
            ScrollView {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(Color.warningText).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        } facts: {
            StageFacts(symbol: "exclamationmark.triangle", left: tr("没有加载", "Not loaded"), right: "")
        }
    }

    static var icon: IconToken { IconToken(.symbol("puzzlepiece.extension", fallback: .plugin), color: .gray) }
}

struct AddCommandStage: View {
    let compact: Bool
    let canSave: Bool
    let add: () -> Void

    static let icon = IconToken(.symbol("plus", fallback: .command), color: .gray)

    var body: some View {
        CommandStageFrame(icon: Self.icon, title: AddCommand.title, name: "", compact: compact) {
            AddCommandButton(add: add).disabled(!canSave)
        } right: {
            StageSummary(
                tr(
                    "自己写一个命令：AI 指令、程序、网页、一段文字，或者打字时的建议。",
                    "Make your own: an AI instruction, a program, a web page, a piece of text, or suggestions as you type."))
        } facts: {
            StageFacts(symbol: "person", left: tr("你自己的命令", "Your own command"), right: "")
        }
    }
}

enum AddCommand {
    static var title: String { tr("添加命令…", "Add Command…") }
}

struct AddCommandButton: View {
    let add: () -> Void

    var body: some View { StageMainButton(tr("添加…", "Add…"), of: tr("命令", "Command"), action: add) }
}
