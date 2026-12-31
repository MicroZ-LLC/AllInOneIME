import CoreGraphics

public enum GhostPlacement {
    public static func line(_ line: CGRect?, caret: CGRect?, previous: CGRect?) -> (line: CGRect, x: CGFloat)? {
        guard let line = line ?? caret else { return nil }
        if line.width <= 2 { return (line, line.minX) }
        func apart(_ rect: CGRect) -> CGFloat { abs(rect.midY - line.midY) }
        if let caret, apart(caret) > line.height { return nil }
        if let caret, apart(caret) <= line.height / 2 { return (line, caret.maxX) }
        if let previous, apart(previous) <= line.height / 2 { return (line, previous.maxX) }
        return caret == nil ? (line, line.minX) : nil
    }

    public static func frame(size: CGSize, caret: CGRect, visible: CGRect?, field: CGRect?, chrome: CGFloat, minimumText: CGFloat,
                             below: Bool = false) -> CGRect? {
        let x = caret.maxX + 1
        var right = visible?.maxX ?? x + size.width
        if let field, field.insetBy(dx: -2, dy: -2).contains(CGPoint(x: caret.midX, y: caret.midY)) { right = min(right, field.maxX) }
        let width = min(size.width, right - x)
        guard width - chrome >= minimumText else { return nil }
        let height = max(caret.height, size.height)
        guard below else { return CGRect(x: x, y: caret.midY - height / 2, width: width, height: height) }
        let under = caret.minY - size.height - 2
        let fits = visible.map { under >= $0.minY } ?? true
        return CGRect(x: x, y: fits ? under : caret.maxY + 2, width: width, height: size.height)
    }
}
