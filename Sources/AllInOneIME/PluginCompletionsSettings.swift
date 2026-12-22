import AllInOneIMECore
import SwiftUI

extension SettingsModel {
    func setCompletionSource(_ source: CompletionSource, of plugin: InstalledPlugin, enabled: Bool) {
        config.setCompletionSource(source, of: plugin, enabled: enabled)
        save()
        if store.persists { SuggestionsShared.settingsChanged() }
    }

    func refreshNow(_ source: CompletionSource, of plugin: InstalledPlugin) {
        guard store.persists else { return }
        SuggestionsShared.refreshNow(plugin: plugin.name, source: source.name)
    }

    func setCompletionSource(_ source: CompletionSource, of command: ScriptCommand, enabled: Bool) {
        let (root, key) = (ExtensionSourceGate.root, Self.extensionReadKey(command))
        extensionSerial += 1
        extensionSwitchPresses[key] = extensionSerial
        guard enabled, !config.followsChanges(of: command, root: root) else {
            extensionSwitchPresses[key] = nil
            config.setCompletionSource(source, of: command, enabled: enabled, digest: nil, root: root)
            savedExtensionSwitch([command])
            return
        }
        let (press, read) = (extensionSerial, extensionReader())
        extensionWork += 1
        Task { [weak self] in
            let digest = await Task.detached(priority: .userInitiated) { read(command, root) }.value
            guard let self else { return }
            self.extensionWork -= 1
            guard self.extensionSwitchPresses[key] == press else { return }
            self.extensionSwitchPresses[key] = nil
            self.extensionReadSerials[key] = nil
            self.extensionDigests[key] = .some(digest)
            self.config.setCompletionSource(source, of: command, enabled: true, digest: digest, root: root)
            self.savedExtensionSwitch([command])
        }
    }

    func savedExtensionSwitch(_ commands: [ScriptCommand]) {
        save()
        if store.persists { SuggestionsShared.settingsChanged() }
        readExtensionDigests(only: commands)
    }

    nonisolated static func extensionReadKey(_ command: ScriptCommand) -> String { command.id + "\u{0}" + command.extensionDirectory.path }

    func extensionReader() -> @Sendable (ScriptCommand, URL) -> String? {
        if let readExtension { return readExtension }
        let store = SuggestionsShared.store
        return { command, root in ExtensionDigest.of(command, root: root, sha256: store.sha256(of:)) }
    }

    func readExtensionDigests(only commands: [ScriptCommand]? = nil) {
        let (root, config) = (ExtensionSourceGate.root, config)
        let pinned = (commands ?? extensionIndex.commands).filter { command in
            guard case .success? = command.completion else { return false }
            return !config.followsChanges(of: command, root: root)
        }
        guard !pinned.isEmpty else { return }
        extensionSerial += 1
        let (serial, read) = (extensionSerial, extensionReader())
        for command in pinned { extensionReadSerials[Self.extensionReadKey(command)] = serial }
        extensionWork += 1
        Task { [weak self] in
            let digests = await Task.detached(priority: .userInitiated) { () -> [String: String?] in
                var digests: [String: String?] = [:], repositories: [String: String?] = [:]
                for command in pinned {
                    let repository = ExtensionDigest.repositoryFolder(of: command, root: root)?.path
                    let digest = repository.flatMap { repositories[$0] } ?? read(command, root)
                    if let repository { repositories[repository] = .some(digest) }
                    digests[SettingsModel.extensionReadKey(command)] = .some(digest)
                }
                return digests
            }.value
            guard let self else { return }
            self.extensionWork -= 1
            for (key, digest) in digests where self.extensionReadSerials[key] == serial {
                self.extensionReadSerials[key] = nil
                self.extensionDigests[key] = .some(digest)
            }
        }
    }

    func completionState(of source: CompletionSource, in command: ScriptCommand) -> ScriptCompletionState {
        let follows = config.followsChanges(of: command, root: ExtensionSourceGate.root)
        let saved = config.approval(of: source, in: command)?.scriptSHA256 ?? ""
        let digest: String? = follows ? nil : extensionDigests[Self.extensionReadKey(command)] ?? saved
        return config.completionState(of: source, in: command, follows: follows, digest: digest)
    }

    func refreshNow(_ source: CompletionSource, of command: ScriptCommand) {
        guard store.persists else { return }
        let key = CompletionSourceKey(extension: command)
        SuggestionsShared.refreshNow(plugin: key.plugin, source: key.source)
    }

    func reloadLists(of bundle: ExtensionBundle) {
        guard store.persists else { return }
        for command in extensionIndex.commands where command.source.bundleName == bundle.name {
            guard case let .success(source)? = command.completion, source.list, config.approval(of: source, in: command) != nil
            else { continue }
            refreshNow(source, of: command)
        }
    }

    func setSuggestions(_ on: Bool) {
        config.suggestions = on ? nil : false
        save()
        if store.persists { SuggestionsShared.settingsChanged() }
    }

    func setShownInCommandList(_ id: String, _ shown: Bool) {
        config.setShownInCommandList(id, shown)
        save()
    }

    func setSuggestionsInsert(_ insert: SuggestionsInsert?) {
        config.suggestionsInsert = insert == .source ? nil : insert
        save()
    }

    func pluginPreference(_ plugin: InstalledPlugin, _ preference: PluginPreference) -> String {
        config.pluginPreferences[plugin.name]?[preference.name] ?? preference.defaultValue ?? ""
    }

    func setPluginPreference(_ plugin: InstalledPlugin, _ preference: PluginPreference, _ value: String) async -> String? {
        guard store.persists else { return nil }
        if preference.kind == .password {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let error = await KeychainPassword.save(value, account: PluginPreference.keychainAccount(plugin: plugin.name, name: preference.name),
                                                    label: "AllInOneIME: \(plugin.name) – \(preference.title.text(chinese: UIText.chinese))")
            if let error { return error }
        } else {
            var values = config.pluginPreferences[plugin.name] ?? [:]
            values[preference.name] = value.isEmpty ? nil : value
            config.pluginPreferences[plugin.name] = values.isEmpty ? nil : values
            save()
        }
        reloadLists(of: plugin)
        return nil
    }

    func removePluginPassword(_ plugin: InstalledPlugin, _ preference: PluginPreference) async -> String? {
        guard store.persists, preference.kind == .password else { return nil }
        let error = await KeychainPassword.remove(account: PluginPreference.keychainAccount(plugin: plugin.name, name: preference.name))
        if error == nil { reloadLists(of: plugin) }
        return error
    }

    private func reloadLists(of plugin: InstalledPlugin) {
        for source in plugin.manifest.completions where source.list && config.approval(of: source, in: plugin) != nil {
            SuggestionsShared.refreshNow(plugin: plugin.name, source: source.name)
        }
    }
}

struct PluginCompletionsView: View {
    @ObservedObject var model: SettingsModel
    let plugin: InstalledPlugin
    @State private var statuses: [String: CompletionSourceStatus] = [:]
    @State private var passwordsSaved: Set<String> = []
    @State private var passwordEndings: [String: String] = [:]
    @State private var error: String?

    var body: some View {
        let manifest = plugin.manifest
        if !manifest.completions.isEmpty || !manifest.refusedCompletions.isEmpty || !manifest.preferences.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(manifest.completions, id: \.name) { source in sourceRow(source) }
                if plugin.hasSuggestions { CommandListSwitch(model: model, id: plugin.name, name: plugin.name) }
                ForEach(manifest.refusedCompletions, id: \.self) { refused in
                    Label((refused.name.map { tr("补全 \($0) 没有加载：", "Completion \($0) not loaded: ") }
                           ?? tr("补全没有加载：", "Completions not loaded: ")) + refused.reason,
                          systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange).padding(.leading, 28)
                }
                ForEach(manifest.preferences, id: \.name) { preference in
                    PluginPreferenceField(preference: preference, value: model.pluginPreference(plugin, preference),
                                          saved: passwordsSaved.contains(preference.name), ending: passwordEndings[preference.name],
                                          save: { value in
                                              change { await model.setPluginPreference(plugin, preference, value) }
                                          },
                                          remove: { change { await model.removePluginPassword(plugin, preference) } })
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .onAppear { readStatuses() }
            .task(id: plugin) { await readPasswords() }
            .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESuggestionsChanged).receive(on: RunLoop.main)) { _ in readStatuses() }
        }
    }

    @ViewBuilder private func sourceRow(_ source: CompletionSource) -> some View {
        let approval = model.config.approval(of: source, in: plugin)
        let changed = approval.map { !$0.holds(for: source, of: plugin) } ?? false
        let on = approval != nil && !changed
        let title = source.title.text(chinese: UIText.chinese)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "text.append").foregroundStyle(.secondary).frame(width: 20)
                Text(title).fontWeight(.medium)
                if let prefix = source.prefix { Text(prefix).font(.body.monospaced()).foregroundStyle(.secondary) }
                Spacer()
                if on, source.list {
                    Button(tr("立即刷新", "Refresh Now")) { model.refreshNow(source, of: plugin) }
                }
                Toggle("", isOn: Binding(get: { on }, set: { model.setCompletionSource(source, of: plugin, enabled: $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .accessibilityLabel(title)
            }
            Group {
                Text(source.summary(hosts: plugin.manifest.hosts)).foregroundStyle(.secondary)
                if let reason = source.inactiveReason(model.config) {
                    Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if changed {
                    Label(tr("打开以后它改过（联系的网址、前缀、查询或脚本），已经关掉：要用的话再打开一次。",
                             "Changed since you turned it on (its hosts, prefix, queries or script), so it's off: turn it on again to use it."),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else if on {
                    if model.config.suggestions == false {
                        Label(tr("建议关着，这些补全不会出现。", "Suggestions are off, so these completions don't show."),
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    if let summary = statuses[source.name]?.summary() {
                        Text(summary).foregroundStyle(.secondary)
                    } else if source.list {
                        Text(tr("还没加载过：第一次用到时加载。", "Not loaded yet: it loads the first time you use it."))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.leading, 28)
        }
        .padding(.leading, 28)
    }

    private func readStatuses() {
        statuses = Dictionary(plugin.manifest.completions.compactMap { source in
            SuggestionsShared.store.status(plugin: plugin.name, source: source.name).map { (source.name, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private func change(_ work: @escaping @MainActor () async -> String?) {
        Task {
            error = await work()
            await readPasswords()
        }
    }

    private func readPasswords() async {
        guard model.store.persists, SettingsModel.looksUpKeys else { return }
        let passwords = plugin.manifest.preferences.filter { $0.kind == .password }.map {
            ($0.name, PluginPreference.keychainAccount(plugin: plugin.name, name: $0.name))
        }
        (passwordsSaved, passwordEndings) = await KeychainPassword.saved(Dictionary(passwords, uniquingKeysWith: { first, _ in first }))
    }
}

private struct PluginPreferenceField: View {
    let preference: PluginPreference
    let value: String
    let saved: Bool
    var ending: String? = nil
    let save: (String) -> Void
    let remove: () -> Void
    @State private var text = ""
    @State private var edited = false
    @State private var editingPassword = false
    @FocusState private var focused: Bool

    var body: some View {
        let title = preference.title.text(chinese: UIText.chinese)
        LabeledContent {
            switch preference.kind {
            case .password:
                KeyRowContent(state: saved ? .saved(ending: ending) : .missing, missing: tr("还没有设置", "Not set yet"),
                              prompt: preference.placeholder ?? tr("粘贴", "Paste it"),
                              removeTitle: { everywhere in
                                  everywhere ? tr("从你所有的 Mac 上移除「\(title)」？", "Remove “\(title)” from all your Macs?")
                                      : tr("从这台 Mac 上移除「\(title)」？", "Remove “\(title)” from this Mac?")
                              },
                              save: save, remove: remove, editing: $editingPassword)
                    .frame(maxWidth: 360)
            case .text:
                TextField("", text: Binding(get: { text }, set: { if $0 != text { text = $0; edited = true } }),
                          prompt: (preference.placeholder ?? preference.defaultValue).map { Text($0) })
                    .labelsHidden().focused($focused)
                    .onSubmit(commitText)
                    .onChange(of: focused) { if !focused { commitText() } }
                    .onAppear { text = value }
                    .onChange(of: value) { if !edited { text = value } }
                    .frame(maxWidth: 220)
            }
        } label: {
            Text(title)
        }
        .padding(.leading, 28)
    }

    private func commitText() {
        guard edited else { return }
        edited = false
        if text != value { save(text) }
        if text.isEmpty { text = value }
    }
}

struct ScriptCompletionView: View {
    @ObservedObject var model: SettingsModel
    let command: ScriptCommand
    @State private var status: CompletionSourceStatus?

    var body: some View {
        switch command.completion {
        case let .success(source)?:
            sourceRow(source)
                .onAppear(perform: readStatus)
                .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESuggestionsChanged).receive(on: RunLoop.main)) { _ in readStatus() }
        case let .failure(refused)?:
            Label(tr("补全没有加载：", "Completions not loaded: ") + refused.reason, systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true).padding(.leading, 28)
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder private func sourceRow(_ source: CompletionSource) -> some View {
        let state = model.completionState(of: source, in: command)
        let (on, changed) = (state.on, state.changed)
        let title = tr("建议", "Suggestions")
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "text.append").foregroundStyle(.secondary).frame(width: 20)
                Text(title).fontWeight(.medium)
                if let prefix = source.prefix { Text(prefix).font(.body.monospaced()).foregroundStyle(.secondary) }
                Spacer()
                if on, source.list {
                    Button(tr("立即刷新", "Refresh Now")) { model.refreshNow(source, of: command) }
                }
                Toggle("", isOn: Binding(get: { on }, set: { model.setCompletionSource(source, of: command, enabled: $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .accessibilityLabel(model.config.commandTrigger + command.name + " " + title)
                    .disabled(state.cantTurnOn != nil && !on)
            }
            Group {
                Text(source.scriptSummary()).foregroundStyle(.secondary)
                if let cantTurnOn = state.cantTurnOn {
                    Label(cantTurnOn, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if let reason = source.inactiveReason(model.config) {
                    Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if changed {
                    Label(CompletionSource.scriptChanged, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else if on {
                    if model.config.suggestions == false {
                        Label(tr("建议关着，这些补全不会出现。", "Suggestions are off, so these completions don't show."),
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    if let summary = status?.summary() {
                        Text(summary).foregroundStyle(status?.error == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    } else if source.list {
                        Text(tr("还没加载过：第一次用到时加载。", "Not loaded yet: it loads the first time you use it."))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.leading, 28)
        }
        .padding(.leading, 28)
    }

    private func readStatus() {
        let key = CompletionSourceKey(extension: command)
        status = SuggestionsShared.store.status(key)
    }
}

struct CommandListSwitch: View {
    @ObservedObject var model: SettingsModel
    let id: String
    let name: String

    var body: some View {
        let trigger = model.config.commandTrigger
        let title = UIText.showInCommandList(trigger: trigger)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "list.bullet").foregroundStyle(.secondary).frame(width: 20)
                Text(title).fontWeight(.medium)
                Spacer()
                Toggle("", isOn: Binding(get: { model.config.showsInCommandList(id) }, set: { model.setShownInCommandList(id, $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .accessibilityLabel(trigger + name + " " + title)
            }
            Text(UIText.showInCommandListHelp(trigger: trigger)).foregroundStyle(.secondary)
                .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.leading, 28)
        }
        .padding(.leading, 28)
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
