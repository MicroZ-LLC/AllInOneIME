import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

/// The settings window's long lists, collapsed (`CollapsedRows`): which are shown whole, for as long as their page is
/// (`SettingsModel.expandedLists`, never saved).
extension SettingsModel {
    /// `kind`'s list of `total` rows as shown now: collapsed, unless it is shown whole.
    func rows(_ kind: CollapsedRows.Kind, total: Int, pinned: [Int]? = nil, always: [Int] = []) -> CollapsedRows {
        CollapsedRows(total: total, pinned: pinned, always: always, expanded: expandedLists.contains(kind))
    }

    /// Show all, or Show less.
    func toggleList(_ kind: CollapsedRows.Kind) {
        if expandedLists.remove(kind) == nil { expandedLists.insert(kind) }
    }

    /// A page shown anew: its lists collapsed, but for the one the window points at (`showList`).
    func collapseLists() {
        expandedLists = []
        showList(of: spot)
    }

    /// The window pointed at a list's section (the settings search landing on it, `point(at:)`): the list shown whole
    /// before the page scrolls to it, since what was searched for (a command, a plugin's preferences) may be in a row
    /// collapsed away.
    func showList(of spot: SettingsSpot?) {
        if let list = spot?.list { expandedLists.insert(list) }
    }
}

extension SettingsSpot {
    /// The long list (`CollapsedRows`) its section holds.
    var list: CollapsedRows.Kind? {
        switch self {
        case .customCommands: return .commands
        case .scriptExtensions: return .extensions
        case .plugins: return .plugins
        default: return nil
        }
    }
}

/// A command of the user's, on Settings → Commands → Your Commands: its icon, name, kind and summary, Edit and Remove; a
/// built-in's name taken, said; from another Mac and not allowed here yet (decision 26), the program it would run, Allow
/// or Remove; a suggestion source, how it is doing.
struct CustomCommandRow: View {
    @ObservedObject var model: SettingsModel
    let command: CustomCommand
    let edit: () -> Void
    let remove: () -> Void

    /// Shown even with the list collapsed (`CollapsedRows.always`): it asks for something to be done.
    static func isPinned(_ command: CustomCommand, _ config: Config) -> Bool {
        config.awaitsConfirmation(command) || SettingsView.hiddenByBuiltIn(command)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                IconTile(icon: CommandIcons.icon(for: command))
                Text(command.shownName(trigger: model.config.commandTrigger)).font(.body.monospaced())
                Text(UIText.customKind(command)).foregroundStyle(.secondary)
                if let summary = command.summary {
                    Text(summary).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button(tr("编辑", "Edit"), action: edit)
                Button(tr("移除…", "Remove…"), action: remove)
            }
            if SettingsView.hiddenByBuiltIn(command) {
                Label(tr("和内置命令重名，不会生效，请改名", "Same name as a built-in command: rename it to use it"),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if model.config.awaitsConfirmation(command) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(UIText.fromAnotherMac(command), systemImage: "desktopcomputer").foregroundStyle(.orange)
                        Text(UIText.runsNothingUntilAllowed()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tr("允许", "Allow")) { model.allowCommand(command) }
                    Button(tr("移除…", "Remove…"), action: remove)
                }
                .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.leading, 36)
            } else if command.type == .suggestions {
                // A suggestion source: how it is doing (its items, last update, last error), or why it isn't used.
                CommandSourceStatus(command: command, config: model.config).padding(.leading, 36)
            }
        }
    }
}
