import CoreGraphics

public enum BesideLayout {
    public static let gap: CGFloat = 8

    public enum Edge: Equatable, Sendable {
        case right, left, below, above
    }

    public static func list(_ size: CGSize, beside command: CGRect, caret: CGRect, commandIsAboveCaret: Bool,
                            visible: CGRect) -> (frame: CGRect, edge: Edge) {
        let level = commandIsAboveCaret ? command.minY : command.maxY - size.height
        let y = min(max(level, visible.minY), visible.maxY - size.height)
        let x = min(max(command.minX, visible.minX), visible.maxX - size.width)
        let below = min(command.minY, caret.minY) - gap - size.height, above = max(command.maxY, caret.maxY) + gap
        let fitsBelow = below >= visible.minY, fitsAbove = above + size.height <= visible.maxY
        func placed(_ x: CGFloat, _ y: CGFloat, _ edge: Edge) -> (frame: CGRect, edge: Edge) {
            (CGRect(origin: CGPoint(x: x, y: y), size: size), edge)
        }
        if command.maxX + gap + size.width <= visible.maxX { return placed(command.maxX + gap, y, .right) }
        if command.minX - gap - size.width >= visible.minX { return placed(command.minX - gap - size.width, y, .left) }
        if commandIsAboveCaret, fitsAbove { return placed(x, above, .above) }
        if fitsBelow { return placed(x, below, .below) }
        if fitsAbove { return placed(x, above, .above) }
        return placed(x, max(below, visible.minY), .below)
    }

    public static func direction(of preview: CGRect, from list: CGRect) -> String {
        if preview.minX >= list.maxX { return "on the panel's right" }
        if preview.maxX <= list.minX { return "on the panel's left" }
        return preview.maxY <= list.minY ? "under the panel" : "over the panel"
    }

    public static func preview(of list: CGRect, command: CGRect, visible: CGRect, size: (CGFloat) -> CGSize) -> CGRect? {
        let wanted = size(list.width)
        guard wanted.width > 0, wanted.height > 0 else { return nil }
        let size = CGSize(width: min(wanted.width, list.width), height: wanted.height)
        let under = CGRect(origin: CGPoint(x: list.minX, y: list.minY - gap - size.height), size: size)
        let over = CGRect(origin: CGPoint(x: list.minX, y: list.maxY + gap), size: size)
        return [under, over].first { visible.contains($0) && !$0.intersects(command) }
    }

    public static func image(_ size: CGSize, inset: CGFloat, list: CGRect, command: CGRect, visible: CGRect) -> (image: CGSize, frame: CGRect)? {
        let room = list.width - 2 * inset
        guard size.width > 0, size.height > 0, room > 0 else { return nil }
        let factor = min(1, room / size.width)
        let image = CGSize(width: max((size.width * factor).rounded(.down), 1), height: max((size.height * factor).rounded(), 1))
        let outer = CGSize(width: image.width + 2 * inset, height: image.height + 2 * inset)
        return preview(of: list, command: command, visible: visible) { _ in outer }.map { (image, $0) }
    }
}
