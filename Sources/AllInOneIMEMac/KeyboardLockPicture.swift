import CoreGraphics
import Foundation

public enum KeyboardLockPicture {
    public static let size = CGSize(width: 292, height: 124)
    public static let keyboard = CGRect(x: 0, y: 14, width: 292, height: 110)
    public static let body = CGRect(x: 116, y: 57, width: 60, height: 46)
    public static let shackle = CGRect(x: 129, y: 30, width: 34, height: 34)
    public static let shackleWidth: CGFloat = 7
    public static let opening: TimeInterval = 0.95

    private static let edge: CGFloat = 9
    private static let gap: CGFloat = 5
    private static let rows: [[CGFloat]] = [
        Array(repeating: 1, count: 12),
        [1.5] + Array(repeating: 1, count: 10) + [1.5],
        [2] + Array(repeating: 1, count: 9) + [2],
        [1, 1, 1.5, 6, 1.5, 1, 1],
    ]

    public static let keys: [CGRect] = rows.enumerated().flatMap { row, widths in
        let height = (keyboard.height - 2 * edge - gap * CGFloat(rows.count - 1)) / CGFloat(rows.count)
        let unit = (keyboard.width - 2 * edge - gap * CGFloat(widths.count - 1)) / widths.reduce(0, +)
        var x = keyboard.minX + edge
        return widths.map { width in
            defer { x += width * unit + gap }
            return CGRect(x: x, y: keyboard.minY + edge + CGFloat(row) * (height + gap), width: width * unit, height: height)
        }
    }

    public static func light(on key: CGRect, pressed: Double, opened: Double) -> Double {
        let across = (key.midX - keyboard.minX) / keyboard.width
        let reached = eased((pressed * (1 + softEdge) - across) / softEdge) * (1 - eased(opened / 0.5))
        guard opened > 0, opened < 1 else { return reached }
        let far = hypot(keyboard.width / 2, keyboard.height)
        let away = hypot(key.midX - body.midX, key.midY - body.midY) - opened * (far + 2 * waveWidth)
        let wave = exp(-pow(away / waveWidth, 2)) * (1 - eased((opened - 0.7) / 0.3))
        return max(reached, wave)
    }

    public static func color(on key: CGRect, dark: Bool) -> MagicKeyPalette.RGB {
        MagicKeyBurstPalette(dark: dark).hue(0.5 + (key.midX - keyboard.minX) / keyboard.width)
    }

    public static func shackleLift(opened: Double) -> CGFloat { 13 * eased(opened / 0.25) }

    public static func shackleSwing(opened: Double) -> CGFloat { cos(eased((opened - 0.18) / 0.4) * .pi) }

    private static let softEdge = 0.18
    private static let waveWidth = 26.0

    private static func eased(_ share: Double) -> Double {
        let share = min(max(share, 0), 1)
        return share * share * (3 - 2 * share)
    }
}
