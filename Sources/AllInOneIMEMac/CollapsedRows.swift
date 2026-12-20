import AllInOneIMECore
import Foundation

public struct CollapsedRows: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable { case servers, commands, extensions, plugins }

    public static let threshold = 3

    public let total: Int
    public let pinned: [Int]?
    public let always: [Int]
    public let expanded: Bool

    public init(total: Int, pinned: [Int]? = nil, always: [Int] = [], expanded: Bool = false) {
        self.total = total
        self.pinned = pinned
        self.always = always
        self.expanded = expanded
    }

    public var isCollapsible: Bool { total > Self.threshold }

    public var shownIndexes: [Int] {
        guard total > 0 else { return [] }
        guard isCollapsible, !expanded else { return Array(0..<total) }
        let shown = (pinned ?? Array(0..<Self.threshold)) + always
        return Set(shown).filter { (0..<total).contains($0) }.sorted()
    }

    public var hiddenCount: Int { max(total, 0) - shownIndexes.count }

    public var showsToggle: Bool { isCollapsible }

    public func toggled() -> CollapsedRows {
        CollapsedRows(total: total, pinned: pinned, always: always, expanded: !expanded)
    }

    public func expandedIfHides(_ index: Int) -> CollapsedRows {
        shownIndexes.contains(index) ? self : CollapsedRows(total: total, pinned: pinned, always: always, expanded: true)
    }

    public func toggleTitle(_ kind: Kind) -> String {
        if expanded { return tr("收起 ▴", "Show less ▴") }
        switch kind {
        case .servers: return tr("显示全部 \(total) 个服务器 ▸", "Show all \(total) servers ▸")
        case .commands: return tr("显示全部 \(total) 个命令 ▸", "Show all \(total) commands ▸")
        case .extensions: return tr("显示全部 \(total) 个扩展 ▸", "Show all \(total) extensions ▸")
        case .plugins: return tr("显示全部 \(total) 个插件 ▸", "Show all \(total) plugins ▸")
        }
    }

    public func toggleAccessibilityLabel(_ kind: Kind) -> String {
        toggleTitle(kind).replacingOccurrences(of: "▸", with: "").replacingOccurrences(of: "▴", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    public func shown<Item>(_ items: [Item], from start: Int = 0) -> [Item] {
        shownIndexes.compactMap { items.indices.contains($0 - start) ? items[$0 - start] : nil }
    }
}
