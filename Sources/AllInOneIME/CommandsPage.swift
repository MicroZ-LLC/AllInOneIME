import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension SettingsView {
    @ViewBuilder var commandsPage: some View {
        librarySection
        builtinSection
        installedPluginsSection
        myCommandsSection
        ExtensionSourcesSection(model: model, disclosure: $foldersAndSources, folders: AnyView(extensionFolderRows))
    }

    private var librarySection: some View {
        Section {
            CommandRow(model: model, row: .library, icon: IconToken(.symbol("puzzlepiece.extension", fallback: .plugin), color: .blue),
                       title: SettingsPage.plugins.title, detail: librarySummary) {
                open(.plugins, SettingsRoute(cameFrom: .library))
            }
            .settingsRow(.plugins, shown: model.spot)
        } header: {
            Text(SettingsPage.commands.title).font(.title2.bold()).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
        }
    }

    private var librarySummary: String {
        let (installed, updates) = (model.plugins.count, model.pluginUpdates)
        let have = installed == 0 ? tr("还没有安装插件", "No plugins installed yet") : tr("\(installed) 个已安装", "\(installed) installed")
        guard updates > 0 else { return have }
        return have + tr("，", ", ", key: "pluginLibrary.comma")
            + (updates == 1 ? tr("1 个有更新", "1 update", key: "pluginLibrary.oneUpdate") : tr("\(updates) 个有更新", "\(updates) updates", key: "pluginLibrary.updates"))
    }

    private var builtinSection: some View {
        Section {
            ForEach(Command.builtins, id: \.name) { command in
                BuiltinRow(model: model, command: command, open: builtinSettings(command))
            }
        } header: {
            CommandsHeader(tr("自带", "Built In"))
        }
    }

    private func builtinSettings(_ command: Command) -> (() -> Void)? {
        let from = SettingsRoute.Row.builtin(command.name)
        if let preset = command.preset {
            return { open(.ai, SettingsRoute(aiCommand: AICommandRow.presetPrefix + preset.rawValue, cameFrom: from)) }
        }
        switch command {
        case .question: return { open(.ai, SettingsRoute(cameFrom: from), spot: .questionContinueIn) }
        case .agent: return { open(.agent, SettingsRoute(cameFrom: from)) }
        case .note: return { open(.notes, SettingsRoute(cameFrom: from)) }
        default: return nil
        }
    }

    @ViewBuilder private var installedPluginsSection: some View {
        if !model.plugins.isEmpty || !model.skippedPlugins.isEmpty || model.pluginError != nil {
            Section {
                let rows = model.rows(.plugins, total: model.plugins.count)
                ForEach(rows.shown(model.plugins), id: \.name) { plugin in pluginRow(plugin) }
                if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .plugins) { model.toggleList(.plugins) } }
                ForEach(model.skippedPlugins, id: \.folder) { skipped in
                    Label(tr("没有加载 \(skipped.folder)：", "Not loaded, \(skipped.folder): ") + skipped.reason,
                          systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
                if let error = model.pluginError { Text(error).foregroundStyle(.red) }
            } header: {
                CommandsHeader(tr("已安装的插件", "Installed Plugins"))
            }
        }
    }

    private func pluginRow(_ plugin: InstalledPlugin) -> some View {
        let summary = plugin.manifest.summary?.text(chinese: UIText.chinese)
        let title = PluginTitle.of(name: plugin.name, summary: summary)
        let hasUpdate = if case .update? = model.libraryStatus[plugin.name] { true } else { false }
        return CommandRow(model: model, row: .plugin(plugin.name), icon: IconToken.plugin(plugin), title: title,
                          detail: BuiltinRow.line(model.config.commandTrigger + plugin.name, summary ?? "", title: title, model),
                          note: hasUpdate ? tr("有更新", "Update available") : plugin.isLocal ? tr("本地插件", "Local plugin") : nil) {
            open(.plugins, SettingsRoute(plugin: plugin.name, cameFrom: .plugin(plugin.name)))
        }
    }

    private var myCommandsSection: some View {
        Section {
            ForEach(model.config.customCommands.filter { $0.type == .prompt }, id: \.name) { command in
                CommandRow(model: model, row: .aiCommand(command.name), icon: IconToken.custom(command),
                           title: command.shownName(trigger: model.config.commandTrigger),
                           detail: command.summary ?? UIText.customKind(command)) {
                    open(.ai, SettingsRoute(aiCommand: command.name, cameFrom: .aiCommand(command.name)))
                }
            }
            let commands = model.config.customCommands.filter { $0.type != .prompt }
            let rows = model.rows(.commands, total: commands.count,
                                  always: commands.indices.filter { CustomCommandRow.isPinned(commands[$0], model.config) })
            ForEach(rows.shownIndexes, id: \.self) { index in
                CustomCommandRow(model: model, command: commands[index],
                                 edit: { commandEdit = CommandEdit(index: index, command: commands[index]) },
                                 remove: { commandToDelete = commands[index] })
            }
            if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .commands) { model.toggleList(.commands) } }
            ForEach(Array(model.config.refusedCustomCommands.enumerated()), id: \.offset) { _, refused in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).frame(width: 20)
                        Text(model.config.commandTrigger + (refused.name ?? "?")).font(.body.monospaced())
                        Spacer()
                        Button(tr("移除…", "Remove…")) { refusedToDelete = refused }
                    }
                    Text(UIText.describe(refused)).font(.caption).foregroundStyle(.orange).padding(.leading, 36)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(tr("添加命令…", "Add Command…")) {
                commandEdit = CommandEdit(index: nil, command: CustomCommand(name: "", type: .run))
            }
            .modifier(RowMark(model: model, row: .newCommand))
            scriptExtensionRows
        } header: {
            CommandsHeader(SettingsSpot.customCommands.title).settingsRow(.customCommands, shown: model.spot)
        } footer: {
            ChordText(model.config.magicChord.map { MagicKeyText.customCommandsFooter(chord: $0, language: UIText.language) }
                    ?? tr("保存后，在任意输入框开头打 @ 加名字就能用，和 @improve 一样。",
                          "Once saved, type @ and its name at the start of any text field, like @improve.").replacingOccurrences(of: "@", with: model.config.commandTrigger),
                      style: .caption1).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!model.canSave)
    }
}

struct CommandsHeader: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View { Text(title).font(.headline).foregroundStyle(.primary).padding(.top, 6).accessibilityAddTraits(.isHeader) }
}
