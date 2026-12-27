import AllInOneIMECore
import SwiftUI

extension SettingsModel {
    func isEnabled(_ id: String) -> Bool { store.isEnabled(id) }

    func setPreference(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference, _ value: String) {
        guard persists else { return }
        guard preference.kind == .password else {
            _ = store.setPreference(bundle, preference, value)
            refreshExtensionsInBackground()
            return reloadLists(of: bundle)
        }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        changePassword(of: bundle) {
            await KeychainPassword.save(
                value, account: ExtensionBundle.Preference.keychainAccount(bundle: bundle.name, name: preference.name),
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

struct ExtensionFolderRows: View {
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
        let shown = Shown(
            folders: model.extensionFolders, files: model.extensionIndex.commands.map(\.file),
            bundles: model.extensionIndex.bundles.map(\.folder))
        Group {
            ForEach(folded.bringing, id: \.path) { folder in folderRow(folder) }
            if !folded.others.isEmpty {
                DisclosureGroup(isExpanded: $showsOthers) {
                    ForEach(folded.others, id: \.path) { folder in folderRow(folder) }
                } label: {
                    Label(
                        folded.others.count == 1
                            ? tr("另外 1 个文件夹没有新命令", "1 more folder with no new commands")
                            : tr("另外 \(folded.others.count) 个文件夹没有新命令", "\(folded.others.count) more folders with no new commands"),
                        systemImage: "folder"
                    ).foregroundStyle(Color.quietText)
                }
                .disclosureGroupStyle(RowDisclosureStyle())
            }
            Button(tr("添加文件夹…", "Add Folder…")) { model.addExtensionFolder() }
                .task(id: shown) { folded = await Self.fold(shown) }
        }
    }

    private nonisolated static func fold(_ shown: Shown) async -> Folded {
        let files = shown.files.map { $0.resolvingSymlinksInPath().path } + shown.bundles.map { $0.resolvingSymlinksInPath().path + "/" }
        var folded = Folded()
        for folder in shown.folders {
            let root = folder.url.resolvingSymlinksInPath().path + "/"
            if !folder.hidden, files.contains(where: { $0.hasPrefix(root) }) {
                folded.bringing.append(folder)
            } else {
                folded.others.append(folder)
            }
        }
        return folded
    }

    private func folderRow(_ folder: ExtensionStore.Folder) -> some View {
        HStack {
            Image(systemName: folder.found ? "sparkle.magnifyingglass" : "folder").foregroundStyle(Color.quietText)
                .frame(width: 20)
            Text(folder.path).font(.body.monospaced()).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(folder.hidden ? Color.quietText : .primary)
            Text(folder.hidden ? tr("自动找到 · 已隐藏", "found · hidden") : folder.found ? tr("自动找到", "found") : tr("添加的", "added"))
                .font(.caption).foregroundStyle(Color.quietText)
            Spacer()
            Button(tr("在访达中显示", "Show in Finder")) { model.revealExtensionFolder(folder) }
            Button(folder.found ? (folder.hidden ? tr("显示", "Show") : tr("隐藏", "Hide")) : tr("移除", "Remove")) {
                model.removeExtensionFolder(folder)
            }
        }
    }
}

struct FoldersAndSourcesLabel: View {
    var body: some View {
        HStack(spacing: 10) {
            LightTile(IconToken(.symbol("folder", fallback: .terminal), color: .gray))
            Text(tr("文件夹和来源", "Folders and sources"))
        }
    }
}
