import CoreGraphics

public enum BesideLayout {
    public static let gap: CGFloat = 8
    static let caretGap: CGFloat = 4

    public struct Kept: Equatable, Sendable {
        public var command: CGRect
        public var caret: CGRect

        public init(command: CGRect, caret: CGRect) {
            (self.command, self.caret) = (command, caret)
        }

        func leavesCaretsLineClear(_ frame: CGRect) -> Bool {
            frame.minY >= caret.maxY || frame.maxY <= caret.minY
        }
    }

    public enum Edge: Equatable, Sendable {
        case right, left, below, above
    }

    private static func level(_ height: CGFloat, with kept: Kept, commandIsAboveCaret: Bool, visible: CGRect) -> CGFloat {
        let command = kept.command, caret = kept.caret
        let level = min(max(commandIsAboveCaret ? command.minY : command.maxY - height, visible.minY), visible.maxY - height)
        let across = commandIsAboveCaret ? caret.minY - caretGap - height : caret.maxY + caretGap
        let covers = !kept.leavesCaretsLineClear(CGRect(x: 0, y: level, width: 1, height: height))
        return covers && across >= visible.minY && across + height <= visible.maxY ? across : level
    }

    public static func list(_ size: CGSize, beside kept: Kept, commandIsAboveCaret: Bool, visible: CGRect) -> (frame: CGRect, edge: Edge) {
        let command = kept.command, caret = kept.caret
        let y = level(size.height, with: kept, commandIsAboveCaret: commandIsAboveCaret, visible: visible)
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

    public static func roomWhereNothingFits(_ size: CGSize, beside kept: Kept, commandIsAboveCaret: Bool, visible: CGRect) -> CGFloat? {
        let (frame, edge) = list(size, beside: kept, commandIsAboveCaret: commandIsAboveCaret, visible: visible)
        guard frame.intersects(kept.command) || !kept.leavesCaretsLineClear(frame) else { return nil }
        let isAtSide = edge == .right || edge == .left
        let bottom = isAtSide ? kept.caret.minY - caretGap : min(kept.command.minY, kept.caret.minY) - gap
        let top = isAtSide ? kept.caret.maxY + caretGap : max(kept.command.maxY, kept.caret.maxY) + gap
        let under = bottom - visible.minY, over = visible.maxY - top
        return max(under, over).rounded(.down)
    }

    public static func direction(of preview: CGRect, from list: CGRect) -> String {
        if preview.minX >= list.maxX { return "on the panel's right" }
        if preview.maxX <= list.minX { return "on the panel's left" }
        return preview.maxY <= list.minY ? "under the panel" : "over the panel"
    }

    public static func preview(of list: CGRect, beside kept: Kept, visible: CGRect, size: (CGFloat) -> CGSize) -> CGRect? {
        let wanted = size(list.width)
        guard wanted.width > 0, wanted.height > 0 else { return nil }
        let size = CGSize(width: min(wanted.width, list.width), height: wanted.height)
        let under = CGRect(origin: CGPoint(x: list.minX, y: list.minY - gap - size.height), size: size)
        let over = CGRect(origin: CGPoint(x: list.minX, y: list.maxY + gap), size: size)
        return ([under, over] + atSides(size, of: list, beside: kept, visible: visible)).first { visible.contains($0) && !$0.intersects(kept.command) && kept.leavesCaretsLineClear($0) }
    }

    private static func atSides(_ size: CGSize, of list: CGRect, beside kept: Kept, visible: CGRect) -> [CGRect] {
        let right = list.maxX + gap, left = list.minX - gap - size.width
        let outerFirst = list.midX < kept.command.midX ? [left, right] : [right, left]
        let levels = [list.maxY - size.height, list.minY].map { min(max($0, visible.minY), visible.maxY - size.height) }
        let clearOfCaret = [kept.caret.minY - caretGap - size.height, kept.caret.maxY + caretGap]
        return outerFirst.flatMap { x in (levels + clearOfCaret).map { CGRect(origin: CGPoint(x: x, y: $0), size: size) } }
    }

    public static func image(_ size: CGSize, inset: CGFloat, list: CGRect, beside kept: Kept, visible: CGRect) -> (image: CGSize, frame: CGRect)? {
        let room = list.width - 2 * inset
        guard size.width > 0, size.height > 0, room > 0 else { return nil }
        let factor = min(1, room / size.width)
        let image = CGSize(width: max((size.width * factor).rounded(.down), 1), height: max((size.height * factor).rounded(), 1))
        let outer = CGSize(width: image.width + 2 * inset, height: image.height + 2 * inset)
        return preview(of: list, beside: kept, visible: visible) { _ in outer }.map { (image, $0) }
    }
}
