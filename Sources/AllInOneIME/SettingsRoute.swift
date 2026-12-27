import AllInOneIMECore
import SwiftUI

struct SettingsRoute: Equatable {
    var aiCommand: String?
    var cameFrom: CommandShelf.Tile?
}

extension SettingsView {
    func open(_ page: SettingsPage, _ route: SettingsRoute, spot: SettingsSpot? = nil) {
        model.route = route
        self.page = page
        model.point(at: spot)
    }

    func leave(to page: SettingsPage) {
        if model.route != SettingsRoute() { model.route = SettingsRoute() }
        self.page = page
    }

    func showTile(_ tile: CommandShelf.Tile) {
        model.spot = nil
        model.route = SettingsRoute()
        model.commandsPlace.land(on: tile)
        page = .commands
    }

    func backToCommands() {
        let builtins: [SettingsPage: Command] = [.agent: .agent, .notes: .note]
        if let tile = model.route.cameFrom ?? builtins[page].map({ .builtin($0.name) }) { return showTile(tile) }
        leave(to: .commands)
    }
}

extension SettingsSpot {
    var commandsTab: CommandShelf.Tab? {
        switch self {
        case .plugins, .suggestions, .suggestionsInsert, .appInserts: return .plugins
        case .customCommands, .scriptExtensions, .extensionSources: return .mine
        default: return nil
        }
    }
}

struct BackButton: View {
    let page: SettingsPage
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 22, height: 22).foregroundStyle(Color.quietText)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(page.title)
        .accessibilityLabel(label)
    }

    static func to(_ page: SettingsPage) -> String { tr("返回\(page.title)", "Back to \(page.title)") }
}
