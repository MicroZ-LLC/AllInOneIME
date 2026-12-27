import CoreGraphics

struct MagicKeyBurstPalette {
    let dark: Bool

    private var band: [MagicKeyPalette.RGB] {
        (dark ? [0x3F7CF5, 0xA9DCFF, 0xFFF6EE, 0xFFC98F, 0xF08C4A, 0x9A86EC, 0x8F84FF]
              : [0x2F62EE, 0x2F9FE0, 0x8F7CF0, 0xF0963C, 0xE2682A, 0x7A5CE8, 0x5548E0]).map { MagicKeyPalette.RGB(hex: $0) }
    }

    private static let white = MagicKeyPalette.RGB(hex: 0xFFFFFF)
    private var lavender: MagicKeyPalette.RGB { MagicKeyPalette.RGB(hex: dark ? 0xA99EFF : 0x6A5BE6) }
    var aura: MagicKeyPalette.RGB { MagicKeyPalette.RGB(hex: dark ? 0x9D92FF : 0x8F7CFF) }
    var beamTip: MagicKeyPalette.RGB { MagicKeyPalette.RGB(hex: dark ? 0xF4F1FF : 0x8072EE) }
    var halo: MagicKeyPalette.RGB { MagicKeyPalette.RGB(hex: dark ? 0xB8ADFF : 0x8F7CFF) }

    func ink(heat: Double) -> MagicKeyPalette.RGB {
        let ink = MagicKeyPalette.RGB(hex: dark ? 0xE8E8EA : 0x3A3A3C), hot = dark ? Self.white : MagicKeyPalette.RGB(hex: 0x6A4CF0)
        return ink.mixed(with: hot, heat)
    }

    func hue(_ turn: Double) -> MagicKeyPalette.RGB {
        let band = self.band, place = (turn - turn.rounded(.down)) * Double(band.count)
        let index = min(Int(place), band.count - 1), share = place - Double(index)
        return band[index].mixed(with: band[(index + 1) % band.count], share * share * (3 - 2 * share))
    }

    func color(of streak: MagicKeyBurst.Streak) -> CGColor {
        let color = hue(streak.hue).mixed(with: lavender, streak.lavender)
        return color.mixed(with: Self.white, dark ? streak.whiteness : 0).cgColor(streak.opacity * (dark ? 0.8 : 0.95))
    }

    static let ringSteps = 28

    func ringColors(floor: Double) -> [CGColor] {
        (0...Self.ringSteps).map { step in
            let share = Double(step) / Double(Self.ringSteps)
            return hue(share).cgColor(floor + (1 - floor) * pow(0.5 + 0.5 * cos((share - 0.5) * 2 * .pi), 1.4))
        }
    }
}

extension MagicKeyPalette {
    public static func litText(dark: Bool) -> RGB { MagicKeyBurstPalette(dark: dark).ink(heat: 1) }
    public static func litTextGlow(dark: Bool) -> RGB { MagicKeyBurstPalette(dark: dark).halo }
}

extension MagicKeyPalette.RGB {
    func mixed(with other: Self, _ share: Double) -> Self {
        let share = min(max(share, 0), 1)
        return Self(red: red + (other.red - red) * share, green: green + (other.green - green) * share, blue: blue + (other.blue - blue) * share)
    }
}
