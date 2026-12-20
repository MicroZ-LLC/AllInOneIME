import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension SettingsModel {
    func rows(_ kind: CollapsedRows.Kind, total: Int, pinned: [Int]? = nil, always: [Int] = []) -> CollapsedRows {
        CollapsedRows(total: total, pinned: pinned, always: always, expanded: expandedLists.contains(kind))
    }

    func toggleList(_ kind: CollapsedRows.Kind) {
        if expandedLists.remove(kind) == nil { expandedLists.insert(kind) }
    }

    func collapseLists() {
        expandedLists = []
        showList(of: spot)
    }

    func showList(of spot: SettingsSpot?) {
        if let list = spot?.list { expandedLists.insert(list) }
    }
}

extension SettingsSpot {
    var list: CollapsedRows.Kind? {
        switch self {
        case .customCommands: return .commands
        case .scriptExtensions: return .extensions
        case .plugins: return .plugins
        default: return nil
        }
    }
}

struct CustomCommandRow: View {
    @ObservedObject var model: SettingsModel
    let command: CustomCommand
    let edit: () -> Void
    let remove: () -> Void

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
                CommandSourceStatus(command: command, config: model.config).padding(.leading, 36)
            }
        }
    }
}
