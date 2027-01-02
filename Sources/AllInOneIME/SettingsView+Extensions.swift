import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsView {
    @ViewBuilder func scriptExtensionRows(matching query: String) -> some View {
        let bundles = model.extensionIndex.bundles.filter { model.matches($0, query) }
        let loose = model.extensionIndex.commands.filter { $0.source.bundleName == nil && model.matches($0, query) }
        let rows = model.rows(.extensions, total: bundles.count + loose.count)
        ForEach(rows.shown(bundles), id: \.name) { bundle in bundleRow(bundle) }
        ForEach(rows.shown(loose, from: bundles.count), id: \.id) { command in extensionRow(command) }
        if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .extensions) { model.toggleList(.extensions) } }
        if query.isEmpty { scriptExtensionNotes }
    }

    static var scriptsHelp: FeatureHelp {
        FeatureHelp(title: SettingsSpot.scriptExtensions.title,
                    line: UIText.triggered(tr("每个脚本是一个 @ 命令，名字取自文件名（weekly-report.sh → @weeklyreport），写法见 docs/extensions.md。",
                                              "Each script is an @ command named after its file (weekly-report.sh → @weeklyreport); see docs/extensions.md.")))
    }

    @ViewBuilder var extensionFolderRows: some View {
        HStack {
            Button(tr("打开插件文件夹", "Open Plugins Folder")) { model.openPluginsFolder() }
            Button(tr("刷新", "Refresh")) { model.refreshPluginsInBackground() }
        }
        BlockToggle(isOn: $model.config.findRaycastScripts) {
            explained(tr("自动查找 Raycast 脚本", "Find Raycast scripts automatically"),
                      tr("用聚焦（Spotlight）找带 @raycast 元数据的脚本，它们所在的文件夹会列在下面，用不着的可以隐藏。",
                         "Spotlight finds scripts with @raycast metadata; their folders are listed below, and you can hide the ones you don't want."))
        }
        ExtensionFolderRows(model: model, showsOthers: $showsOtherFolders)
        if !model.extensionIndex.identical.isEmpty {
            let identical = model.extensionIndex.identical
            Label(identical.count == 1 ? tr("跳过了 1 个完全相同的副本", "Skipped 1 identical copy")
                      : tr("跳过了 \(identical.count) 个完全相同的副本", "Skipped \(identical.count) identical copies"),
                  systemImage: "doc.on.doc")
                .font(BlockLayout.note).foregroundStyle(Color.quietText)
                .help(identical.map { ExtensionStore.abbreviated($0.path) }.joined(separator: "\n"))
        }
    }

    @ViewBuilder private func bundleRow(_ bundle: ExtensionBundle) -> some View {
        let on = model.isEnabled(bundle.name)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "shippingbox.fill").foregroundStyle(Color.quietText).frame(width: 20)
                Text(bundle.title).fontWeight(.medium)
                Text([bundle.version, bundle.author].compactMap { $0 }.joined(separator: " · ")).font(BlockLayout.note).foregroundStyle(Color.quietText)
                Spacer()
                Toggle("", isOn: Binding(get: { on }, set: { model.setEnabled(bundle.name, $0) })).labelsHidden().toggleStyle(.settingsSwitch)
                    .controlSize(.small)
            }
            ForEach(bundle.preferences, id: \.name) { preference in
                PreferenceField(preference: preference, value: model.preference(bundle, preference),
                                saved: model.passwordsSaved.contains(bundle.name + "/" + preference.name),
                                save: { model.setPreference(bundle, preference, $0) },
                                ending: model.passwordEndings[bundle.name + "/" + preference.name],
                                remove: { model.removePassword(bundle, preference) })
                .padding(.leading, 28)
            }
            if on {
                ForEach(model.extensionIndex.commands.filter { $0.source.bundleName == bundle.name }, id: \.id) { command in
                    extensionRow(command).padding(.leading, 28)
                }
            }
        }
    }

    private func extensionRow(_ command: ScriptCommand) -> some View {
        let hidden = model.hiddenExtensions[command.id]
        let on = model.isEnabled(command.id) && hidden == nil
        let name = model.extensionNames[command.id] ?? command.name
        let input = command.input == .none ? tr("不用输入", "no input")
            : command.arguments.count == 1 ? tr("1 个参数", "1 argument") : tr("\(command.arguments.count) 个参数", "\(command.arguments.count) arguments")
        let traits = [command.background ? tr("后台", "background") : UIText.name(command.output), input,
                      command.status != nil ? tr("状态", "status") : nil].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                LightTile(IconToken.script(command))
                Text(model.config.commandPrefix + name).font(.body.monospaced()).foregroundStyle(on ? .primary : Color.quietText)
                Text(command.title).lineLimit(1).foregroundStyle(on ? .primary : Color.quietText)
                if command.source == .raycast { Text("Raycast").font(BlockLayout.note).foregroundStyle(Color.quietText) }
                Spacer()
                Text(traits).font(BlockLayout.note).foregroundStyle(Color.quietText)
                Toggle("", isOn: Binding(get: { model.isEnabled(command.id) }, set: { model.setEnabled(command.id, $0) }))
                    .labelsHidden().toggleStyle(.settingsSwitch).controlSize(.small)
            }
            if let description = command.description {
                Text(description).font(BlockLayout.note).foregroundStyle(Color.quietText).lineLimit(2).padding(.leading, 28)
            }
            if let hidden {
                Label(tr("没有加载：", "Not loaded: ") + UIText.describe(hidden, file: command.file), systemImage: "exclamationmark.triangle")
                    .font(BlockLayout.note).foregroundStyle(Color.warningText).padding(.leading, 28)
            }
            if command.completion != nil, model.isEnabled(command.id) {
                ScriptCompletionView(model: model, command: command).padding(.top, 2)
                if command.hasSuggestions { CommandListSwitch(model: model, id: command.id, name: name).padding(.top, 4) }
            }
        }
        .help(ExtensionStore.abbreviated(command.file.path))
    }
}
