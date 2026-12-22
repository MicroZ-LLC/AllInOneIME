import AllInOneIMECore
import SwiftUI

extension SettingsModel {
    func setPreference(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference, _ value: String) {
        guard persists else { return }
        guard preference.kind == .password else {
            _ = store.setPreference(bundle, preference, value)
            refreshExtensionsInBackground()
            return reloadLists(of: bundle)
        }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        changePassword(of: bundle) {
            await KeychainPassword.save(value, account: ExtensionBundle.Preference.keychainAccount(bundle: bundle.name, name: preference.name),
                                        label: "AllInOneIME: \(bundle.title) – \(preference.title)")
        }
    }

    func removePassword(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference) {
        guard persists, preference.kind == .password else { return }
        changePassword(of: bundle) {
            await KeychainPassword.remove(account: ExtensionBundle.Preference.keychainAccount(bundle: bundle.name, name: preference.name))
        }
    }

    private func changePassword(of bundle: ExtensionBundle, _ change: @escaping @Sendable () async -> String?) {
        Task { [weak self] in
            let error = await change()
            guard let self else { return }
            self.extensionError = error
            self.refreshExtensionsInBackground()
            self.reloadLists(of: bundle)
        }
    }
}

enum KeychainPassword {
    static func save(_ value: String, account: String, label: String) async -> String? {
        do {
            try APIKeys.save(value, account: account, label: label)
            return nil
        } catch {
            return tr("没有存进钥匙串：", "Couldn't save it in the keychain: ") + error.localizedDescription
        }
    }

    static func remove(account: String) async -> String? {
        do {
            try APIKeys.remove(account: account)
            return nil
        } catch {
            return tr("没能从钥匙串里移除：", "Couldn't remove it from the keychain: ", key: "extensionKey.removeFailed") + error.localizedDescription
        }
    }

    static func saved(_ accounts: [String: String]) async -> (saved: Set<String>, endings: [String: String]) {
        (Set(accounts.filter { APIKeys.hasKeychainKey(account: $0.value) }.keys), accounts.compactMapValues { APIKeys.keyEnding(account: $0) })
    }
}

extension SettingsView {
    @ViewBuilder var scriptExtensionRows: some View {
        SectionTitle(SettingsSpot.scriptExtensions.title, icon: CommandIcons.scripts)
            .settingsRow(.scriptExtensions, shown: model.spot)
        let (bundles, loose) = (model.extensionIndex.bundles, model.extensionIndex.commands.filter { $0.source.bundleName == nil })
        let rows = model.rows(.extensions, total: bundles.count + loose.count)
        ForEach(rows.shown(bundles), id: \.name) { bundle in bundleRow(bundle) }
        ForEach(rows.shown(loose, from: bundles.count), id: \.id) { command in extensionRow(command) }
        if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .extensions) { model.toggleList(.extensions) } }
        ForEach(model.skippedExtensions, id: \.self) { skipped in
            let file = skipped.file.lastPathComponent == ExtensionBundle.manifestName
                ? skipped.file.deletingLastPathComponent().lastPathComponent + "/" + skipped.file.lastPathComponent
                : skipped.file.lastPathComponent
            Label(tr("没有加载 \(file)：", "Not loaded, \(file): ") + UIText.describe(skipped.problem, file: skipped.file),
                  systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(.orange)
        }
        if model.extensionIndex.commands.isEmpty, model.skippedExtensions.isEmpty {
            Text(tr("还没有扩展。把脚本、扩展包或 Raycast 的脚本命令放进「文件夹和来源…」里的文件夹就行。",
                    "No extensions yet. Put scripts, extension bundles or Raycast Script Commands in a folder under “Folders and sources…”."))
                .font(.caption).foregroundStyle(.secondary)
        }
        if let error = model.extensionError { Text(error).foregroundStyle(.red) }
        Text(tr("每个脚本是一个 @ 命令，名字取自文件名（convert-timestamp.sh → @converttimestamp），写法见 docs/extensions.md。",
                "Each script is an @ command named after its file (convert-timestamp.sh → @converttimestamp); see docs/extensions.md.")
                .replacingOccurrences(of: "@", with: model.config.commandTrigger))
            .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder var extensionFolderRows: some View {
        HStack {
            Button(tr("打开插件文件夹", "Open Plugins Folder")) { model.openPluginsFolder() }
            Button(tr("刷新", "Refresh")) { model.refreshPluginsInBackground() }
        }
        Toggle(isOn: $model.config.findRaycastScripts) {
            titled(tr("自动查找 Raycast 脚本", "Find Raycast scripts automatically"),
                   tr("用聚焦（Spotlight）找带 @raycast 元数据的脚本，它们所在的文件夹会列在下面，用不着的可以隐藏。",
                      "Spotlight finds scripts with @raycast metadata; their folders are listed below, and you can hide the ones you don't want."))
        }
        ExtensionFolderRows(model: model, showsOthers: $showsOtherFolders)
        Button(tr("添加文件夹…", "Add Folder…")) { model.addExtensionFolder() }
        if !model.extensionIndex.identical.isEmpty {
            let identical = model.extensionIndex.identical
            Label(identical.count == 1 ? tr("跳过了 1 个完全相同的副本", "Skipped 1 identical copy")
                      : tr("跳过了 \(identical.count) 个完全相同的副本", "Skipped \(identical.count) identical copies"),
                  systemImage: "doc.on.doc")
                .font(.caption).foregroundStyle(.secondary)
                .help(identical.map { ExtensionStore.abbreviated($0.path) }.joined(separator: "\n"))
        }
    }

    @ViewBuilder private func bundleRow(_ bundle: ExtensionBundle) -> some View {
        let on = model.isEnabled(bundle.name)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "shippingbox.fill").foregroundStyle(.secondary).frame(width: 20)
                Text(bundle.title).fontWeight(.medium)
                Text([bundle.version, bundle.author].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("", isOn: Binding(get: { on }, set: { model.setEnabled(bundle.name, $0) })).labelsHidden().toggleStyle(.switch)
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
                Text(model.config.commandTrigger + name).font(.body.monospaced()).foregroundStyle(on ? .primary : .secondary)
                Text(command.title).lineLimit(1).foregroundStyle(on ? .primary : .secondary)
                if command.source == .raycast { Text("Raycast").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Text(traits).font(.caption).foregroundStyle(.secondary)
                Toggle("", isOn: Binding(get: { model.isEnabled(command.id) }, set: { model.setEnabled(command.id, $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if let description = command.description {
                Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(2).padding(.leading, 28)
            }
            if let hidden {
                Label(tr("没有加载：", "Not loaded: ") + UIText.describe(hidden, file: command.file), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).padding(.leading, 28)
            }
            if command.completion != nil, model.isEnabled(command.id) {
                ScriptCompletionView(model: model, command: command).padding(.top, 2)
                if command.hasSuggestions { CommandListSwitch(model: model, id: command.id, name: name).padding(.top, 4) }
            }
        }
        .help(ExtensionStore.abbreviated(command.file.path))
    }
}

private struct ExtensionFolderRows: View {
    @ObservedObject var model: SettingsModel
    @Binding var showsOthers: Bool
    @State private var folded = Folded()

    struct Folded: Sendable {
        var bringing: [ExtensionStore.Folder] = []
        var others: [ExtensionStore.Folder] = []
    }

    private struct Shown: Equatable, Sendable {
        var folders: [ExtensionStore.Folder]
        var files: [URL]
        var bundles: [URL]
    }

    var body: some View {
        let shown = Shown(folders: model.extensionFolders, files: model.extensionIndex.commands.map(\.file),
                          bundles: model.extensionIndex.bundles.map(\.folder))
        Group {
            ForEach(folded.bringing, id: \.path) { folder in folderRow(folder) }
            if !folded.others.isEmpty {
                DisclosureGroup(isExpanded: $showsOthers) {
                    ForEach(folded.others, id: \.path) { folder in folderRow(folder) }
                } label: {
                    Label(folded.others.count == 1 ? tr("另外 1 个文件夹没有新命令", "1 more folder with no new commands")
                              : tr("另外 \(folded.others.count) 个文件夹没有新命令", "\(folded.others.count) more folders with no new commands"),
                          systemImage: "folder").foregroundStyle(.secondary)
                }
                .disclosureGroupStyle(RowDisclosureStyle())
            }
            Color.clear.frame(height: 0).listRowSeparator(.hidden).task(id: shown) { folded = await Self.fold(shown) }
        }
    }

    private nonisolated static func fold(_ shown: Shown) async -> Folded {
        let files = shown.files.map { $0.resolvingSymlinksInPath().path } + shown.bundles.map { $0.resolvingSymlinksInPath().path + "/" }
        var folded = Folded()
        for folder in shown.folders {
            let root = folder.url.resolvingSymlinksInPath().path + "/"
            if !folder.hidden, files.contains(where: { $0.hasPrefix(root) }) { folded.bringing.append(folder) } else { folded.others.append(folder) }
        }
        return folded
    }

    private func folderRow(_ folder: ExtensionStore.Folder) -> some View {
        HStack {
            Image(systemName: folder.found ? "sparkle.magnifyingglass" : "folder").foregroundStyle(.secondary)
                .frame(width: 20)
            Text(folder.path).font(.body.monospaced()).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(folder.hidden ? .secondary : .primary)
            Text(folder.hidden ? tr("自动找到 · 已隐藏", "found · hidden") : folder.found ? tr("自动找到", "found") : tr("添加的", "added"))
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button(tr("在访达中显示", "Show in Finder")) { model.revealExtensionFolder(folder) }
            Button(folder.found ? (folder.hidden ? tr("显示", "Show") : tr("隐藏", "Hide")) : tr("移除", "Remove")) {
                model.removeExtensionFolder(folder)
            }
        }
    }
}

private struct PreferenceField: View {
    let preference: ExtensionBundle.Preference
    let value: String
    let saved: Bool
    let save: (String) -> Void
    var ending: String? = nil
    let remove: () -> Void
    @State private var text = ""
    @State private var edited = false
    @State private var editingPassword = false
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            switch preference.kind {
            case .checkbox:
                Toggle("", isOn: Binding(get: { value == "true" }, set: { save($0 ? "true" : "false") })).labelsHidden()
            case .dropdown:
                Picker("", selection: Binding(get: { value }, set: { save($0) })) {
                    ForEach(preference.choices, id: \.value) { Text($0.title).tag($0.value) }
                }
                .labelsHidden().frame(maxWidth: 220)
            case .password:
                KeyRowContent(state: saved ? .saved(ending: ending) : .missing, missing: tr("还没有设置", "Not set yet"),
                              prompt: tr("粘贴", "Paste it"),
                              removeTitle: { everywhere in
                                  everywhere ? tr("从你所有的 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from all your Macs?")
                                      : tr("从这台 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from this Mac?")
                              },
                              save: save, remove: remove, editing: $editingPassword)
                    .frame(maxWidth: 360)
            case .textfield:
                TextField("", text: Binding(get: { text }, set: { if $0 != text { text = $0; edited = true } }),
                          prompt: preference.defaultValue.map { Text($0) })
                    .labelsHidden().focused($focused)
                    .onSubmit(commitText)
                    .onChange(of: focused) { if !focused { commitText() } }
                    .onAppear { text = value }
                    .onChange(of: value) { if !edited { text = value } }
                    .frame(maxWidth: 220)
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(preference.title + (preference.required ? " *" : ""))
                if let description = preference.description {
                    Text(description).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func commitText() {
        guard edited else { return }
        edited = false
        if text != value { save(text) }
    }
}
