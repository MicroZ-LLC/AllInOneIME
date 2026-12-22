import AllInOneIMECore
import SwiftUI

struct SettingsRoute: Equatable {
    enum Row: Hashable {
        case library, builtin(String), plugin(String), aiCommand(String), newCommand
    }

    var plugin: String?
    var aiCommand: String?
    var cameFrom: Row?
    var row: Row?
    var marks = false

    var shownID: AnyHashable? { row.map(AnyHashable.init) ?? aiCommand.map(AnyHashable.init) }
}

extension SettingsView {
    func open(_ page: SettingsPage, _ route: SettingsRoute, spot: SettingsSpot? = nil) {
        model.route = route
        self.page = page
        model.point(at: spot)
    }

    func leave(to page: SettingsPage) {
        model.route = SettingsRoute()
        self.page = page
    }

    func showRow(_ row: SettingsRoute.Row) {
        model.spot = nil
        model.route = SettingsRoute(row: row, marks: true)
        page = .commands
    }

    func backToCommands() {
        model.spot = nil
        model.route = SettingsRoute(row: model.route.cameFrom ?? (page == .plugins ? .library : nil))
        page = .commands
    }
}

struct RowMark: ViewModifier {
    @ObservedObject var model: SettingsModel
    let row: SettingsRoute.Row

    func body(content: Content) -> some View {
        let marked = model.route.marks && model.route.row == row
        content.id(row).overlay {
            if marked {
                RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 2.5).padding(-4).allowsHitTesting(false)
            }
        }
        .task(id: marked) {
            guard marked, (try? await Task.sleep(for: .seconds(2.5))) != nil, model.route.row == row else { return }
            model.route.marks = false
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

    static var toCommands: String { tr("返回命令库", "Back to Commands") }
}
