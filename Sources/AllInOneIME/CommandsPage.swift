import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension SettingsView {
    @ViewBuilder var commandsPage: some View {
        librarySection
        builtinSection
        installedPluginsSection
        myCommandsSection
        scriptExtensionsSection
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
            CommandsHeader(tr("自带", "Built in"))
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
                ForEach(model.plugins, id: \.name) { plugin in pluginRow(plugin) }
                ForEach(model.skippedPlugins, id: \.folder) { skipped in
                    Label(tr("没有加载 \(skipped.folder)：", "Not loaded, \(skipped.folder): ") + skipped.reason,
                          systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Color.warningText)
                }
                if let error = model.pluginError { Text(error).foregroundStyle(Color.errorText) }
            } header: {
                CommandsHeader(tr("已安装的插件", "Installed plugins"))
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
}

struct CommandsHeader: View {
    let title: String
    var spot: SettingsSpot?
    var shown: SettingsSpot?

    init(_ title: String) { self.title = title }

    init(_ spot: SettingsSpot, shown: SettingsSpot?) { (title, self.spot, self.shown) = (spot.title, spot, shown) }

    var body: some View {
        if let spot { label.settingsRow(spot, shown: shown) } else { label }
    }

    private var label: some View {
        Text(title).font(.headline).foregroundStyle(.primary).padding(.top, 6).accessibilityAddTraits(.isHeader)
    }
}
