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
        case .scriptExtensions: return .extensions
        default: return nil
        }
    }
}

struct OwnCommandStage: View {
    @ObservedObject var model: SettingsModel
    let command: CustomCommand
    let compact: Bool
    let edit: () -> Void
    let remove: () -> Void

    static func needsAttention(_ command: CustomCommand, _ config: Config) -> Bool {
        config.awaitsConfirmation(command) || SettingsView.hiddenByBuiltIn(command)
    }

    var body: some View {
        let title = PluginTitle.of(name: command.name, summary: command.summary)
        let name = command.shownName(trigger: model.config.commandTrigger)
        CommandStageFrame(icon: IconToken.custom(command), title: title, name: name, compact: compact) {
            Button(action: edit) { Text(tr("编辑…", "Edit…")).padding(.horizontal, 6) }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).disabled(!model.canSave)
                .accessibilityLabel(tr("编辑…", "Edit…") + " " + title)
            Button(tr("移除…", "Remove…"), action: remove).buttonStyle(.bordered).controlSize(.small).disabled(!model.canSave)
                .accessibilityLabel(tr("移除…", "Remove…") + " " + title)
        } right: {
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                    if let summary = command.summary, summary != title { StageSummary(summary) }
                    StillExample(name: name, sample: CommandExample.of(command), lines: compact ? 2 : 3)
                    warnings
                }
                .padding(.bottom, 12).padding(.trailing, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
        } facts: {
            StageFacts(symbol: "person", left: UIText.customKind(command), right: tr("你自己的命令", "Your own command"))
        }
    }

    @ViewBuilder private var warnings: some View {
        if SettingsView.hiddenByBuiltIn(command) {
            Label(tr("和内置命令重名，不会生效，请改名", "Same name as a built-in command: rename it to use it"), systemImage: "exclamationmark.triangle")
                .font(.subheadline).foregroundStyle(Color.warningText)
        }
        if model.config.awaitsConfirmation(command) {
            Label(UIText.fromAnotherMac(command), systemImage: "desktopcomputer").font(.subheadline).foregroundStyle(Color.warningText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline) {
                Text(UIText.runsNothingUntilAllowed()).font(.subheadline).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(tr("允许", "Allow")) { model.allowCommand(command) }
                Button(tr("移除…", "Remove…"), action: remove)
            }
            .disabled(!model.canSave)
        } else if command.type == .suggestions {
            CommandSourceStatus(command: command, config: model.config)
        }
    }
}
