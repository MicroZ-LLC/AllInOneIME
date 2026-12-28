public enum PanelBlockGround: CaseIterable, Sendable {
    case plain, comesBack

    public typealias Layer = (color: MagicKeyPalette.RGB, alpha: Double)

    public func fill(dark: Bool) -> (top: Layer, bottom: Layer) {
        switch self {
        case .plain:
            let ground: Layer = (PanelGround.gray(dark ? 1 : 0), dark ? 0.045 : 0.035)
            return (ground, ground)
        case .comesBack:
            let light = PanelGround.RGB(hex: dark ? 0xB0A8FF : 0x8C80F0)
            return ((light, dark ? 0.13 : 0.17), (light, dark ? 0.055 : 0.08))
        }
    }

    public func edge(dark: Bool) -> Layer {
        switch self {
        case .plain: (PanelGround.gray(dark ? 1 : 0), dark ? 0.085 : 0.07)
        case .comesBack: (PanelGround.RGB(hex: dark ? 0xC4BEFF : 0x6E60DC), dark ? 0.24 : 0.3)
        }
    }

    public static func heading(dark: Bool) -> MagicKeyPalette.RGB { MagicKeyPalette.RGB(hex: dark ? 0xD6D2FF : 0x4338A6) }

    public func behindText(dark: Bool, seesThrough: Bool) -> [MagicKeyPalette.RGB] {
        let panel = PanelGround.behindText(dark: dark, seesThrough: seesThrough), fill = fill(dark: dark)
        return [fill.top, fill.bottom].flatMap { PanelGround.layer($0.color, $0.alpha, over: panel) }
    }
}

public enum PanelBlockInk: CaseIterable, Sendable {
    case waiting, done, failed

    public typealias RGB = MagicKeyPalette.RGB

    public func onBlocks(dark: Bool) -> RGB {
        let grounds = PanelBlockGround.allCases.flatMap { $0.behindText(dark: dark, seesThrough: true) }
        return MagicKeyPalette.legible(start(dark: dark), on: grounds, minimum: PanelGround.textContrast, dark: dark)
    }

    public func onChosenRow(_ ground: RGB) -> RGB {
        MagicKeyPalette.legible(start(dark: false), on: [ground], minimum: PanelGround.chosenContrast, dark: false)
    }

    private func start(dark: Bool) -> RGB {
        switch self {
        case .waiting: RGB(hex: dark ? 0xFFC685 : 0x8F4A00)
        case .done: RGB(hex: dark ? 0x7FDC9C : 0x13803C)
        case .failed: RGB(hex: dark ? 0xFF9A90 : 0xB3261E)
        }
    }
}
