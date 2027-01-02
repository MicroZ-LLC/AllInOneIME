import Foundation

public enum PanelLight {
    public typealias RGB = MagicKeyPalette.RGB

    public enum Ground: Sendable {
        case dark, light, darkPage, lightPage, darkHearing, lightHearing

        public static func hearing(dark: Bool) -> Ground { dark ? .darkHearing : .lightHearing }
        public static func page(dark: Bool) -> Ground { dark ? .darkPage : .lightPage }
        var isPage: Bool { self == .darkPage || self == .lightPage }

        public var near: RGB {
            switch self {
            case .dark, .darkPage: RGB(hex: 0xDED8FF)
            case .light: RGB(hex: 0x8072EE)
            case .lightPage: RGB(hex: 0xA79EF6)
            case .darkHearing: RGB(hex: 0xBEE6FF)
            case .lightHearing: RGB(hex: 0x0E9EFC)
            }
        }

        public var far: RGB {
            switch self {
            case .dark: RGB(hex: 0x827AE4)
            case .light: RGB(hex: 0x8072EE)
            case .darkPage: RGB(hex: 0x7A70D0)
            case .lightPage: RGB(hex: 0xA79EF6)
            case .darkHearing: RGB(hex: 0x2298FC)
            case .lightHearing: RGB(hex: 0x0E9EFC)
            }
        }

        public func tint(at x: Double) -> RGB {
            near.blended(with: far, isPage ? Self.eased(x, from: 4, over: 24) : min(max(x / 85, 0), 1))
        }

        public func share(at x: Double) -> Double {
            switch self {
            case .dark, .darkHearing: 1
            case .light, .lightHearing: 0.62
            case .darkPage: Self.start(x) * (1 - 0.45 * Self.eased(x, from: 4, over: 16))
            case .lightPage: Self.start(x) * (1 - 0.2 * Self.eased(x, from: 6, over: 10))
            }
        }

        private static func eased(_ x: Double, from start: Double, over length: Double) -> Double {
            let share = min(max((x - start) / length, 0), 1)
            return share * share * (3 - 2 * share)
        }
        private static func start(_ x: Double) -> Double { pow(min(max((x + 4) / 5, 0), 1), 2) }

        public var dust: RGB {
            switch self {
            case .dark: RGB(hex: 0xEEEBFF)
            case .light: RGB(hex: 0x5A4BD0)
            case .darkPage: RGB(hex: 0xDDD8FF)
            case .lightPage: RGB(hex: 0x8A7EEE)
            case .darkHearing: RGB(hex: 0xFFFFFF)
            case .lightHearing: RGB(hex: 0x0868CC)
            }
        }
    }

    public static func caret(dark: Bool) -> RGB { RGB(hex: dark ? 0xFFFFFF : 0x5548C4) }
    public static func hearingCaret(dark: Bool) -> RGB { RGB(hex: dark ? 0x8ACCFF : 0x0078D8) }

    public static let suggestion = RGB(hex: 0x867FD4)
    public static let suggestionEnd = 0.65
    public static let emerging = 0.35
    public static func suggestionLead(lineHeight: Double) -> Double { (lineHeight * 0.5).rounded() }

    public static func suggestionShare(_ index: Int, of count: Int) -> Double {
        1 - (1 - suggestionEnd) * Double(index) / Double(max(count - 1, 3))
    }

    public static func chosenFill(dark: Bool, strong: Bool = false) -> RGB {
        dark ? RGB(hex: strong ? 0xFFFFFF : 0xF1F1F7) : RGB(hex: strong ? 0xA9A9BC : 0xC6C6D4)
    }
    public static let chosenInk = RGB(hex: 0x16171F)
    public static let chosenKeycap = RGB(hex: 0x35325C)
    public static func chosenQuiet(dark: Bool, strong: Bool = false) -> RGB {
        strong ? chosenInk : MagicKeyPalette.legible(RGB(hex: 0x5A5B69), on: [chosenFill(dark: dark)], minimum: PanelGround.chosenContrast, dark: false)
    }

    public static let hover = (dark: 0.09, light: 0.05)

    public static let shareUnderTitle = 0.4

    public static let glide = 0.19
    public static let pulse = 0.45
    public static let arrival = (strength: 1.0, duration: 0.7)
    public static let breath = 2.6
    public static let rest = 4.0

    public struct Reach: Equatable, Sendable {
        public var strength: Double
        public var length: Double

        public static let typing = Reach(strength: 0.85, length: 0.7)
        public static let picking = Reach(strength: 0.7, length: 0.38)
        public static let waiting = Reach(strength: 1, length: 1)
        public static let suggesting = Reach(strength: 1, length: 1)
        public static let amongText = Reach(strength: 0.35, length: 0.38)
        public static let beforeHint = Reach(strength: 0.12, length: 0.38)
        public static let beforeTitle = Reach(strength: 0.8, length: 0.62)
    }

    public enum AfterCaret: Sendable {
        case nothing, text, hint
    }

    public static func reach(waiting: Bool, picking: Bool, after: AfterCaret) -> Reach {
        switch after {
        case .hint: .beforeHint
        case .text: .amongText
        case .nothing: waiting ? .waiting : picking ? .picking : .typing
        }
    }
}

extension MagicKeyPalette.RGB {
    func blended(with other: Self, _ share: Double) -> Self {
        Self(red: red + (other.red - red) * share, green: green + (other.green - green) * share, blue: blue + (other.blue - blue) * share)
    }
}

public struct PanelBeam: Sendable {
    public static let caretHeight = 37.0
    public static let lead = 39.0
    public static let length = 290.0
    public static let height = 170.0

    public static func scale(caretHeight: Double) -> Double { caretHeight / Self.caretHeight * 1.3 }

    private let grain: [Double]

    public init(seed: UInt64 = 8) {
        var random = LightRandom(seed: seed)
        grain = (0..<4096).map { _ in Double.random(in: 0..<1, using: &random) }
    }

    public static func halfHeight(_ along: Double) -> Double { 17 + 25 * pow(max(along, 0), 0.72) }

    public func brightness(x: Double, y: Double) -> Double {
        let along = x / Self.length, edge = exp(-pow(abs(y) / 18.5, 4))
        var light = 0.1 * exp(-pow((x - 60) / (x < 60 ? 37 : 95), 2)) * exp(-(y * y) / (2 * 26 * 26))
        if along < 0 {
            light += 0.44 * exp(x / 3.5) * edge
        } else if along < 1 {
            light += cone(along: along, x: x, y: y) + 0.4 * exp(-x / 8.5) * edge
        }
        return min(max(light * ending(along), 0), 0.96)
    }

    private func ending(_ along: Double) -> Double { min(max((1 - along) * 8, 0), 1) }

    private func cone(along: Double, x: Double, y: Double) -> Double {
        let across = abs(y) / Self.halfHeight(along), softness = (0.24 + 0.5 * along.squareRoot()) * 0.32
        let inside = 1 / (1 + exp((across - 1) / softness))
        let streak = 0.85 + 0.22 * exp(-y * y / 175) + 0.24 * noise(y / (Self.halfHeight(along) + 10) * 7 + 40, along * 2.2 + 5)
        let cloud = 0.76 + 0.48 * noise(x / 31 + 9, y / 17 + 20)
        return inside * pow(1 - along, 2.1) * 0.56 * streak * cloud
    }

    func noise(_ x: Double, _ y: Double) -> Double {
        let column = Int(x.rounded(.down)), row = Int(y.rounded(.down))
        let right = Self.eased(x - Double(column)), down = Self.eased(y - Double(row))
        let top = value(column, row) * (1 - right) + value(column + 1, row) * right
        let bottom = value(column, row + 1) * (1 - right) + value(column + 1, row + 1) * right
        return top * (1 - down) + bottom * down
    }

    private static func eased(_ share: Double) -> Double { share * share * (3 - 2 * share) }

    private func value(_ column: Int, _ row: Int) -> Double { grain[((column * 57 + row * 131) % 4096 + 4096) % 4096] }
}

struct LightRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
