import AllInOneIMECore
import Foundation

public struct OpenRowGrid: Equatable, Sendable {
    public private(set) var columns: [CGFloat]
    public private(set) var pages: [[CGRect]]

    private struct Room {
        var spacing: CGFloat
        var lineSpacing: CGFloat
        var maxWidth: CGFloat
    }

    public init(pages sizes: [[CGSize]], keeping kept: [CGFloat] = [], spacing: CGFloat, lineSpacing: CGFloat, maxWidth: CGFloat) {
        let room = Room(spacing: spacing, lineSpacing: lineSpacing, maxWidth: maxWidth)
        let whole = sizes.filter { Self.width(of: $0.map(\.width), room) <= maxWidth }
        let wrapping = sizes.filter { Self.width(of: $0.map(\.width), room) > maxWidth }
        let shared = Self.sharedColumns(whole.map { $0.map(\.width) }, keeping: kept, room)
        let folded = Self.foldedColumns(wrapping.map { $0.map(\.width) }, room)
        columns = shared
        pages = sizes.map { Self.placed($0, columns: shared, folded: folded, room) }
    }

    public static func lineCount(_ page: [CGRect]) -> Int { Set(page.map(\.minY)).count }

    private static func width(of widths: [CGFloat], _ room: Room) -> CGFloat {
        widths.reduce(0, +) + CGFloat(max(widths.count - 1, 0)) * room.spacing
    }

    private static func widest(_ pages: [[CGFloat]]) -> [CGFloat] {
        (0..<(pages.map(\.count).max() ?? 0)).map { column in
            pages.compactMap { $0.indices.contains(column) ? $0[column] : nil }.max() ?? 0
        }
    }

    private static func sharedColumns(_ pages: [[CGFloat]], keeping kept: [CGFloat], _ room: Room) -> [CGFloat] {
        let held = widest(pages + [kept])
        if width(of: held, room) <= room.maxWidth { return held }
        var left = pages
        while left.count > 1, width(of: widest(left), room) > room.maxWidth {
            let without = left.indices.map { index in
                width(of: widest(left.enumerated().filter { $0.offset != index }.map(\.element)), room)
            }
            guard let narrowest = without.min(), let index = without.firstIndex(of: narrowest) else { break }
            left.remove(at: index)
        }
        return widest(left)
    }

    private static func foldedColumns(_ pages: [[CGFloat]], _ room: Room) -> [CGFloat] {
        let most = pages.map(\.count).max() ?? 0
        for count in stride(from: most, to: 1, by: -1) {
            let lines = pages.flatMap { page in
                stride(from: 0, to: page.count, by: count).map { Array(page[$0..<min($0 + count, page.count)]) }
            }
            let columns = widest(lines)
            if width(of: columns, room) <= room.maxWidth { return columns }
        }
        return []
    }

    private static func placed(_ page: [CGSize], columns: [CGFloat], folded: [CGFloat], _ room: Room) -> [CGRect] {
        let plain = CandidateLayout.flow(page, spacing: room.spacing, lineSpacing: room.lineSpacing, maxWidth: room.maxWidth)
        for grid in [columns, folded] where !grid.isEmpty {
            let made = onColumns(page, grid, room)
            if lineCount(made) <= lineCount(plain) { return made }
        }
        return plain
    }

    private static func onColumns(_ page: [CGSize], _ columns: [CGFloat], _ room: Room) -> [CGRect] {
        var starts: [CGFloat] = [0]
        for width in columns.dropLast() { starts.append((starts.last ?? 0) + width + room.spacing) }
        var frames: [CGRect] = [], next: CGFloat = 0, top: CGFloat = 0, height: CGFloat = 0
        for size in page {
            let start = starts.first { $0 >= next - 0.01 }
            if let start, start + size.width <= room.maxWidth + 0.01 {
                frames.append(CGRect(origin: CGPoint(x: start, y: top), size: size))
            } else {
                top += height + room.lineSpacing
                height = 0
                next = 0
                frames.append(CGRect(origin: CGPoint(x: 0, y: top), size: size))
            }
            next = (frames.last?.maxX ?? 0) + room.spacing
            height = max(height, size.height)
        }
        return frames
    }
}
