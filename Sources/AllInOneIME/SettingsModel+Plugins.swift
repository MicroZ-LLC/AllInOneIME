import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension SettingsModel {
    func refreshPlugins() {
        let (plugins, skipped) = PluginStore.load(from: pluginsFolder, or: PluginSamples.shown, skipped: PluginSamples.skipped)
        take(plugins: plugins, skipped: skipped)
        updateLibraryStatus()
    }

    func refreshPluginsInBackground(then: @escaping @MainActor () -> Void = {}) {
        Task { [weak self] in
            await self?.reloadPlugins()
            then()
        }
    }

    private func reloadPlugins() async {
        let (plugins, skipped) = await Self.loadPlugins(from: pluginsFolder, or: PluginSamples.shown, skipped: PluginSamples.skipped)
        take(plugins: plugins, skipped: skipped)
        await readLibraryStatus()
    }

    private nonisolated static func loadPlugins(from folder: URL, or shown: [InstalledPlugin]?, skipped: [PluginStore.Skipped]) async
        -> (plugins: [InstalledPlugin], skipped: [PluginStore.Skipped]) {
        PluginStore.load(from: folder, or: shown, skipped: skipped)
    }

    private func take(plugins: [InstalledPlugin], skipped: [PluginStore.Skipped]) {
        (self.plugins, skippedPlugins) = (plugins, skipped)
        if persists, config.approveNewPlugins(plugins) {
            save()
            SuggestionsShared.settingsChanged()
        }
    }

    func uninstall(_ plugin: InstalledPlugin) { uninstall(named: plugin.name) { try PluginStore.uninstall(plugin) } }

    func uninstall(_ skipped: PluginStore.Skipped) {
        let folder = pluginsFolder
        uninstall(named: skipped.folder) { try PluginStore.uninstall(skipped, from: folder) }
    }

    private func uninstall(named name: String, _ trash: @escaping @Sendable () throws -> Void) {
        guard persists else { return }
        Task { [weak self] in
            let error = await Self.problem(in: trash)
            guard let self else { return }
            self.pluginError = error
            if error == nil, self.config.forgetPlugin(name) { self.save() }
            await self.reloadPlugins()
            LivePlugins.rescan { SuggestionsShared.settingsChanged() }
        }
    }

    private nonisolated static func problem(in trash: @Sendable () throws -> Void) async -> String? {
        do {
            try trash()
            return nil
        } catch {
            return tr("无法删除插件：", "Couldn't remove the plugin: ") + error.localizedDescription
        }
    }

    func setAddon(_ name: String, installed: Bool) {
        config.setAddon(name, installed: installed)
        guard persists else { return }
        save()
        refreshExtensionsInBackground()
    }

    func openPluginsFolder() { Self.createAndOpen(PluginStore.directory) }

    static func createAndOpen(_ folder: URL) {
        Task {
            await create(folder)
            NSWorkspace.shared.openWithoutWaiting(folder)
        }
    }

    private nonisolated static func create(_ folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    var libraryHost: String { library.host }

    var libraryFetchTitle: String? {
        guard libraryError == nil else { return nil }
        return libraryEntries == nil ? tr("浏览插件库…", "Browse Library…") : tr("刷新插件库", "Refresh Library")
    }

    func loadLibrary() {
        if Self.looksUpKeys, libraryEntries == nil, libraryError == nil { refreshLibrary(tellsFailure: false) }
    }

    func refreshLibrary(tellsFailure: Bool = true) {
        guard persists, !libraryBusy else { return }
        libraryBusy = true
        libraryError = nil
        let library = self.library
        Task { [weak self] in
            switch await SettingsStore.libraryEntries(library) {
            case let .success(entries):
                self?.libraryEntries = entries
                await self?.readLibraryStatus()
            case let .failure(error):
                if tellsFailure { self?.libraryError = error.message }
            }
            self?.libraryBusy = false
        }
    }

    func updateLibraryStatus() { Task { [weak self] in await self?.readLibraryStatus() } }

    private func readLibraryStatus() async {
        guard persists, let entries = libraryEntries else { return }
        let status = await Self.status(of: entries, in: library)
        if libraryEntries == entries { libraryStatus = status }
    }

    private nonisolated static func status(of entries: [PluginIndex.Entry], in library: PluginLibrary) async -> [String: PluginLibrary.Status] {
        Dictionary(entries.map { ($0.name, library.status(of: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    func showLibrary(_ entries: [PluginIndex.Entry]?, status: [String: PluginLibrary.Status], error: String? = nil) {
        (libraryEntries, libraryStatus, libraryError) = (entries, status, error)
    }

    var pluginUpdates: Int {
        plugins.count { if case .update? = libraryStatus[$0.name] { true } else { false } }
    }

    func install(_ entry: PluginIndex.Entry) {
        guard persists, installingPlugin == nil else { return }
        installingPlugin = entry.name
        installError = nil
        let library = self.library
        let fresh = !plugins.contains { $0.name == entry.name }
        Task { [weak self] in
            let error = await SettingsStore.install(entry, from: library)
            guard let self else { return }
            if error == nil, fresh, self.config.forgetPlugin(entry.name) { self.save() }
            await self.reloadPlugins()
            self.installError = error.map { InstallFailure(plugin: entry.name, message: $0) }
            self.installingPlugin = nil
            LivePlugins.rescan {}
        }
    }

    struct InstallFailure: Equatable {
        var plugin: String
        var message: String
    }
}
