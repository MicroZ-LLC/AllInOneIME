import Foundation

public enum PanelGround {
    public typealias RGB = MagicKeyPalette.RGB

    public static let textContrast = 4.7
    public static let chosenContrast = 4.8

    public static func base(dark: Bool) -> (white: Double, alpha: Double) { dark ? (0.085, 0.75) : (0.995, 0.5) }

    public static func materialOverWindow(dark: Bool) -> [RGB] { (dark ? [0.1, 0.29] : [0.698, 0.965]).map(gray) }

    public static func solid(dark: Bool) -> RGB { gray(base(dark: dark).white) }

    public static func behindText(dark: Bool, seesThrough: Bool) -> [RGB] {
        guard seesThrough else { return [solid(dark: dark)] }
        return [solid(dark: dark)] + layer(solid(dark: dark), base(dark: dark).alpha, over: materialOverWindow(dark: dark))
    }

    public static func layer(_ color: RGB, _ alpha: Double, over grounds: [RGB]) -> [RGB] {
        grounds.map { ground in
            RGB(
                red: color.red * alpha + ground.red * (1 - alpha), green: color.green * alpha + ground.green * (1 - alpha),
                blue: color.blue * alpha + ground.blue * (1 - alpha))
        }
    }

    public static func gray(_ white: Double) -> RGB { RGB(red: white, green: white, blue: white) }
}
