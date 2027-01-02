import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func refreshExtensions(discover: Bool = false) {
        extensionFolders = ExtensionStore.folders(config, found: LiveExtensions.found)
        show(LiveExtensions.load(config), passwordsOffMain: false)
        if discover, persists { LiveExtensions.discoverIfDue(config, force: true) { [weak self] in self?.refreshExtensions() } }
    }

    func refreshExtensionsInBackground(discover: Bool = false) {
        extensionFolders = ExtensionStore.folders(config, found: LiveExtensions.found)
        LiveExtensions.loadInBackground(config) { [weak self] index in self?.show(index, passwordsOffMain: true) }
        if discover, persists { LiveExtensions.discoverIfDue(config, force: true) { [weak self] in self?.refreshExtensionsInBackground() } }
    }

    private func show(_ index: ExtensionIndex, passwordsOffMain: Bool) {
        extensionIndex = index
        let enabled = index.enabled(config.disabledExtensions)
        let enabledSnippets = index.enabledSnippets(config.disabledExtensions)
        let hidden = Command.hiddenScripts(enabled, custom: config.customCommands, plugins: plugins, snippets: enabledSnippets, absent: config.absentAddons)
        let catalog = Command.catalog(config.customCommands, plugins: plugins, scripts: enabled, snippets: enabledSnippets, absent: config.absentAddons)
        extensionNames = Dictionary(catalog.compactMap { command in command.script.map { ($0.id, command.name) } },
                                    uniquingKeysWith: { first, _ in first })
        snippetNames = Dictionary(catalog.compactMap { command -> (String, String)? in
            guard command.kind == .snippet, let bundle = command.bundle, let custom = command.custom else { return nil }
            return (bundle + "/" + custom.name, command.name)
        }, uniquingKeysWith: { first, _ in first })
        hiddenSnippets = Dictionary(Command.hiddenSnippets(enabledSnippets, scripts: enabled, custom: config.customCommands, plugins: plugins, absent: config.absentAddons)
            .map { ($0.snippet.id, .nameTaken($0.snippet.name, by: $0.owner)) }, uniquingKeysWith: { first, _ in first })
        skippedExtensions = index.skipped
        hiddenExtensions = Dictionary(hidden.map { ($0.script.id, .nameTaken($0.script.name, by: $0.owner)) }, uniquingKeysWith: { first, _ in first })
        let bundles = persists ? index.bundles : []
        if passwordsOffMain {
            Task { [weak self] in
                let (saved, endings) = await Task.detached(priority: .userInitiated) { Self.passwords(of: bundles) }.value
                guard let self else { return }
                (self.passwordsSaved, self.passwordEndings) = (saved, endings)
            }
        } else {
            (passwordsSaved, passwordEndings) = Self.passwords(of: bundles)
        }
        readExtensionDigests()
    }

    nonisolated static func passwords(of bundles: [ExtensionBundle]) -> (saved: Set<String>, endings: [String: String]) {
        let preferences = bundles.flatMap { bundle in
            bundle.preferences.filter { $0.kind == .password }.map {
                (bundle.name + "/" + $0.name, ExtensionBundle.Preference.keychainAccount(bundle: bundle.name, name: $0.name))
            }
        }
        let saved = Set(preferences.compactMap { APIKeys.hasKeychainKey(account: $0.1) ? $0.0 : nil })
        let endings = Dictionary(preferences.compactMap { name, account in APIKeys.keyEnding(account: account).map { (name, $0) } },
                                 uniquingKeysWith: { first, _ in first })
        return (saved, endings)
    }

    func addExtensionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = tr("添加", "Add")
        panel.message = tr("选择放脚本或扩展包的文件夹", "Choose a folder of scripts or extension bundles")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.addExtensionFolder(ExtensionStore.abbreviated(url.path))
        refreshExtensionsInBackground()
    }

    func removeExtensionFolder(_ folder: ExtensionStore.Folder) {
        store.removeExtensionFolder(folder)
        refreshExtensionsInBackground()
    }

    func revealExtensionFolder(_ folder: ExtensionStore.Folder) {
        if folder.path == ExtensionStore.defaultFolder, persists { Self.createAndOpen(folder.url) } else { NSWorkspace.shared.openWithoutWaiting(folder.url) }
    }

    func setEnabled(_ id: String, _ on: Bool) {
        store.setEnabled(id, on)
        refreshExtensionsInBackground()
    }

    func preference(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference) -> String {
        store.preference(bundle, preference)
    }
}
