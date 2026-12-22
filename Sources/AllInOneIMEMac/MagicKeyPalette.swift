import Foundation

public enum MagicKeyPalette {
    public struct RGB: Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init(hex: Int) {
            self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }

        var luminance: Double {
            func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
    }

    public static func problemText(dark: Bool) -> RGB { RGB(hex: dark ? 0xFF8A80 : 0xB3261E) }

    public static func recommendedText(dark: Bool) -> RGB { RGB(hex: dark ? 0x6CB4FF : 0x0050C0) }

    public static func secondaryText(dark: Bool) -> RGB { RGB(hex: dark ? 0xB8B8B8 : 0x5C5C5C) }

    public static func prominentFill(dark: Bool) -> RGB { RGB(hex: 0x0066D6) }

    public static func warning(dark: Bool) -> RGB { RGB(hex: dark ? 0xFF9F0A : 0xC25E00) }

    public static func quietBackdrops(dark: Bool) -> [RGB] {
        (dark ? [0.16, 0.3] : [0.995, 0.8]).map { RGB(red: $0, green: $0, blue: $0) }
    }

    public static func border(dark: Bool) -> RGB { RGB(hex: dark ? 0x8C8C8C : 0x7A7A7A) }

    public static func keyFaces(dark: Bool) -> [RGB] { dark ? [RGB(hex: 0x28282B), RGB(hex: 0x1F1F22)] : [RGB(hex: 0xFFFFFF), RGB(hex: 0xF4F4F5)] }

    public static func legible(_ color: RGB, on backgrounds: [RGB], minimum: Double, dark: Bool) -> RGB {
        func passes(_ candidate: RGB) -> Bool { backgrounds.allSatisfy { contrast(candidate, $0) >= minimum } }
        guard !passes(color) else { return color }
        let target = dark ? 1.0 : 0.0
        var result = color
        for step in 1...20 {
            let t = Double(step) * 0.05
            result = RGB(red: color.red * (1 - t) + target * t, green: color.green * (1 - t) + target * t, blue: color.blue * (1 - t) + target * t)
            if passes(result) { return result }
        }
        return result
    }

    public static func caret(accent: RGB, dark: Bool) -> RGB { legible(accent, on: keyFaces(dark: dark), minimum: 3, dark: dark) }

    public static func contrast(_ first: RGB, _ second: RGB) -> Double {
        let (light, dark) = (max(first.luminance, second.luminance), min(first.luminance, second.luminance))
        return (light + 0.05) / (dark + 0.05)
    }
}
