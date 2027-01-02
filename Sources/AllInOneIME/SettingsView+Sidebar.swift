import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsView {
    var query: String {
        get { sidebar.query }
        nonmutating set { sidebar.query = newValue }
    }

    var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var results: [SettingsSearchResult] {
        typed.isEmpty ? [] : SettingsSearchResult.search(typed, config: model.config, plugins: model.plugins.map(\.name))
    }

    var pageList: some View {
        SettingsSidebarList(page: page, issues: assistant.issues.map(\.element),
                            updates: extensionSources.updateCount(for: model.config.extensionSources), full: sidebar.isFull, pick: pickPage)
    }

    private func pickPage(_ new: SettingsPage) {
        leave(to: new)
        sidebar.pagePicked()
    }

    func resultRow(_ index: Int, @ViewBuilder _ label: () -> some View) -> some View {
        Button {
            chosen = index
            pick(index)
        } label: {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(index == chosen ? Color.settingsChosen(dark: 0.22) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(index == chosen ? .isSelected : [])
    }

    func moveChoice(_ step: Int) -> KeyPress.Result {
        guard !typed.isEmpty else { return .ignored }
        let results = self.results
        chosen = min(max(chosen + step, 0), results.count)
        follow(results)
        return .handled
    }

    func follow(_ results: [SettingsSearchResult]) {
        guard results.indices.contains(chosen) else { return }
        show(results[chosen])
    }

    func pick(_ index: Int) {
        let results = self.results
        if results.indices.contains(index) {
            show(results[index])
            sidebar.pagePicked()
        } else if index == results.count, !typed.isEmpty {
            assistant.request = typed
            assistant.sendRequest()
        }
    }

    private func show(_ result: SettingsSearchResult) {
        switch result {
        case let .spot(spot):
            leave(to: spot.destination)
            model.point(at: spot, search: typed)
        case let .builtin(command): showTile(.of(command))
        }
    }
}
