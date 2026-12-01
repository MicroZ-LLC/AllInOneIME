import AllInOneIMECore
import Foundation

/// A long list in Settings, collapsed (owner, 0.7.7: "MCP should be a list that can be collapsed. Commands too, if there
/// are many."), one behaviour for every such list: Settings → AI's MCP servers, Settings → Commands' Your Commands,
/// Script Extensions and Plugins. Up to `threshold` rows (3, owner, 2026-11-30) show all of them, with no toggle. A
/// longer list (4 or more) starts collapsed each time its page is built (`SettingsModel.expandedLists`, never saved): the
/// rows `pinned` (the MCP servers checked) or else the first `threshold`, with those in `always` (a command awaiting
/// confirmation), then the toggle row "Show all N … ▸" (the input method's `CollapsibleRowsToggle`); expanded, every row,
/// then "Show less ▴". Pure logic, here in the Mac's library so that its tests reach it; the view stays with the settings
/// window.
public struct CollapsedRows: Equatable, Sendable {
    /// Which list: what its toggle row calls its rows.
    public enum Kind: CaseIterable, Sendable { case servers, commands, extensions, plugins }

    /// The most rows a list shows whole, with no toggle, and the rows a longer one shows collapsed (unless `pinned`): 3
    /// for every list (owner, 2026-11-30).
    public static let threshold = 3

    public let total: Int
    /// The rows shown collapsed (indexes into 0..<total; others ignored); nil: the first `threshold`.
    public let pinned: [Int]?
    /// The rows shown collapsed whatever else is.
    public let always: [Int]
    public let expanded: Bool

    public init(total: Int, pinned: [Int]? = nil, always: [Int] = [], expanded: Bool = false) {
        self.total = total
        self.pinned = pinned
        self.always = always
        self.expanded = expanded
    }

    public var isCollapsible: Bool { total > Self.threshold }

    /// The rows shown, in order: every one, unless collapsed.
    public var shownIndexes: [Int] {
        guard total > 0 else { return [] }
        guard isCollapsible, !expanded else { return Array(0..<total) }
        let shown = (pinned ?? Array(0..<Self.threshold)) + always
        return Set(shown).filter { (0..<total).contains($0) }.sorted()
    }

    public var hiddenCount: Int { max(total, 0) - shownIndexes.count }

    public var showsToggle: Bool { isCollapsible }

    /// Show all, or Show less.
    public func toggled() -> CollapsedRows {
        CollapsedRows(total: total, pinned: pinned, always: always, expanded: !expanded)
    }

    /// Expanded if row `index` is hidden (the settings search landing on it), else as it is.
    public func expandedIfHides(_ index: Int) -> CollapsedRows {
        shownIndexes.contains(index) ? self : CollapsedRows(total: total, pinned: pinned, always: always, expanded: true)
    }

    /// The toggle row's text: how many rows the list has in all, collapsed; expanded, Show less.
    public func toggleTitle(_ kind: Kind) -> String {
        if expanded { return tr("收起 ▴", "Show less ▴") }
        switch kind {
        case .servers: return tr("显示全部 \(total) 个服务器 ▸", "Show all \(total) servers ▸")
        case .commands: return tr("显示全部 \(total) 个命令 ▸", "Show all \(total) commands ▸")
        case .extensions: return tr("显示全部 \(total) 个扩展 ▸", "Show all \(total) extensions ▸")
        case .plugins: return tr("显示全部 \(total) 个插件 ▸", "Show all \(total) plugins ▸")
        }
    }

    /// What VoiceOver reads for the toggle row: its text without the arrow.
    public func toggleAccessibilityLabel(_ kind: Kind) -> String {
        toggleTitle(kind).replacingOccurrences(of: "▸", with: "").replacingOccurrences(of: "▴", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// Those of `items` shown, `items` being the list's rows from `start` on (Script Extensions: the bundles, then the
    /// commands of none).
    public func shown<Item>(_ items: [Item], from start: Int = 0) -> [Item] {
        shownIndexes.compactMap { items.indices.contains($0 - start) ? items[$0 - start] : nil }
    }
}
