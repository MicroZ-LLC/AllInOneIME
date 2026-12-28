import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct TasksWidget: View {
    @ObservedObject var panel: FloatingPanel
    @State private var opened: Set<AgentTaskList.Group.Kind> = []
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: FloatingPanelView.gap) { blocks }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Self.title)
    }

    private static var title: String { tr("Claude 任务", "Claude Tasks") }

    @ViewBuilder
    private var blocks: some View {
        switch panel.tasks {
        case .loading:
            one { WidgetLine(text: tr("正在读取…", "Loading…")) }
        case .notInstalled:
            one { WidgetLine(text: tr("没有安装 Claude Code（找不到 claude 命令）", "Claude Code isn't installed (no claude command)")) }
        case let .failed(text):
            one { Text(text).font(.system(size: 11)).foregroundStyle(Color.panelError).lineLimit(3).blockText() }
        case let .list(rows) where rows.isEmpty:
            one { EmptyListLine(list: .tasks, panel: panel) }
        case let .list(rows):
            let groups = AgentTaskList.groups(rows, matching: panel.taskQuery)
            if rows.count > AgentTaskList.shown || !panel.taskQuery.isEmpty { search }
            if groups.isEmpty { one { WidgetLine(text: tr("没有匹配的任务", "No matching tasks")) } }
            ForEach(groups) { group in block(group) }
        }
    }

    private func one<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        PanelBlock(title: Self.title, symbol: "sparkles", content: content)
    }

    private func block(_ group: AgentTaskList.Group) -> some View {
        let comesBack = group.kind == .returning
        return PanelBlock(title: group.heading, symbol: comesBack ? "character.cursor.ibeam" : "terminal", ground: comesBack ? .comesBack : .plain) {
            VStack(alignment: .leading, spacing: 0) {
                if group.rows.isEmpty { empty(group) }
                let folded = opened.contains(group.kind) ? 0 : group.rows.count - group.shown
                ForEach(group.rows.dropLast(folded)) { row in task(row) }
                if folded > 0 { more(folded, of: group.kind) } else if group.rows.count > group.shown { less(of: group.kind) }
            }
        }
    }

    private func empty(_ group: AgentTaskList.Group) -> some View {
        CommandHintLine(text: group.emptyLine(agentRunsInBackground: LiveConfig.current.agentRunsInBackground), panel: panel)
    }

    private func inTerminal(_ row: AgentTaskRow) -> PanelRowAction {
        PanelRowAction(label: tr("在终端里打开", "Open in Terminal")) { panel.openInTerminal(row) }
    }

    private func more(_ count: Int, of kind: AgentTaskList.Group.Kind) -> some View {
        Button { panel.click { opened.insert(kind) } } label: {
            HStack(spacing: 4) {
                Text(tr("还有 \(count) 个…", "\(count) more…"))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).accessibilityHidden(true)
            }
            .unfolding()
        }
        .buttonStyle(.plain)
    }

    private func less(of kind: AgentTaskList.Group.Kind) -> some View {
        Button { panel.click { opened.remove(kind) } } label: { Text(tr("收起 ▴", "Show less ▴")).unfolding() }.buttonStyle(.plain)
    }

    private var search: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Color.panelQuiet)
            TextField(tr("搜索任务", "Search tasks"), text: $panel.taskQuery)
                .textFieldStyle(.plain).font(.system(size: 12))
                .onExitCommand { if panel.taskQuery.isEmpty { panel.closeDropDown() } else { panel.taskQuery = "" } }
            if !panel.taskQuery.isEmpty {
                Button { panel.taskQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(Color.panelQuiet)
                    .accessibilityLabel(tr("清除搜索", "Clear the search"))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .panelBlock(.plain, scheme, radius: 14)
    }

    private func task(_ row: AgentTaskRow) -> some View {
        let ago = row.started.map { RelativeTime.ago($0, now: panel.now, language: UIText.language, style: .short) }
        let hint = row.leadsBack ? tr("回到交代它的地方", "Goes back to where you asked") : tr("在终端里打开", "Opens it in Terminal")
        return Button { panel.click { panel.open(row) } } label: {
            StatusRow(title: row.title, mark: StatusRow.Mark(row), ago: ago, line: row.line, goesBack: row.leadsBack)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.title, row.isCutShort ? nil : FloatingPanel.progressName(row.progress), ago, row.line].compactMap { $0 }
            .joined(separator: tr("，", ", ", key: "panel.clauseSeparator")))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(hint)
        .help(hint)
        .swipeable(.task(row.id), in: panel, scheme: scheme, also: row.goesBack ? inTerminal(row) : nil)
    }
}

extension AgentTaskRow {
    var leadsBack: Bool { goesBack && (progress != .done || reply != nil || returns != nil) }
}

private extension View {
    func unfolding() -> some View {
        font(.system(size: 11)).panelInk(.quiet)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, StatusMark.width + StatusMark.gap)
            .panelRow()
    }
}
