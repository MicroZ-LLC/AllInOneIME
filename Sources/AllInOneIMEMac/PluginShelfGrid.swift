import CoreGraphics
import Foundation

public struct PluginShelfGrid: Equatable, Sendable {
    public enum Move: Sendable { case left, right, up, down }

    public static let cellWidth: CGFloat = 94
    public static let spacing: CGFloat = 6

    public var sections: [[String]]
    public var columns: Int

    public init(sections: [[String]], columns: Int) {
        (self.sections, self.columns) = (sections, max(1, columns))
    }

    public static func columns(width: CGFloat) -> Int {
        max(1, Int((width + spacing) / (cellWidth + spacing)))
    }

    public func moved(from id: String?, _ move: Move) -> String? {
        let all = sections.flatMap { $0 }
        guard let id, let index = all.firstIndex(of: id) else { return all.first }
        switch move {
        case .left: return all[max(index - 1, 0)]
        case .right: return all[min(index + 1, all.count - 1)]
        case .up: return inRow(of: id, step: -1)
        case .down: return inRow(of: id, step: 1)
        }
    }

    private var rows: [[String]] {
        sections.flatMap { section in
            stride(from: 0, to: section.count, by: columns).map { Array(section[$0..<min($0 + columns, section.count)]) }
        }
    }

    private func inRow(of id: String, step: Int) -> String {
        let rows = rows
        guard let row = rows.firstIndex(where: { $0.contains(id) }), let column = rows[row].firstIndex(of: id),
            rows.indices.contains(row + step)
        else { return id }
        let next = rows[row + step]
        return next[min(column, next.count - 1)]
    }
}

public enum SummaryDetail {
    public static func of(_ summary: String, title: String) -> String {
        guard summary.hasPrefix(title), title != summary else { return summary }
        let rest = summary.dropFirst(title.count).trimmingCharacters(in: .whitespaces)
        guard let mark = rest.first, "：:，,(（".contains(mark) else { return summary }
        var detail = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        if "(（".contains(mark), let last = detail.last, ")）".contains(last) { detail.removeLast() }
        return detail.isEmpty ? summary : detail
    }
}
