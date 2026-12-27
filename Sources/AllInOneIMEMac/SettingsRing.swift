import CoreGraphics
import Foundation

public enum SettingsRing {
    public static let side: CGFloat = 24
    public static let room: CGFloat = 8

    static let radius = 11.0
    static let gear: CGFloat = 12.5
    static let labelGap: CGFloat = 3
    static let labelLead: CGFloat = 11
    static let pixels = 3.0

    public static let opening = 0.55
    public static let easing = (0.32, 0.72, 0.0, 1.0)
    public static let fade: CGFloat = 18
    static let turn = (calm: 27.0, open: 7.0)
    static let swell = (calm: 18.0, open: 5.0)
    static let brightness = (calm: Float(0.85), open: Float(1))
    static let flash = 0.55
    static let press = 0.28

    static func band(dark: Bool) -> [PanelLight.RGB] {
        let night = [0x303BCE, 0x345AE2, 0x4982F2, 0x73ADFB, 0xA6D1FC, 0xD3E7F5, 0xF2EBE2, 0xFEDEBF,
                     0xFDC694, 0xF5A970, 0xE08A62, 0xB96C6B, 0x8B537C, 0x62418D, 0x4434A1, 0x352FB7]
        let day = [0x3D48D9, 0x385CE6, 0x3678EE, 0x4494F1, 0x65A8F0, 0x8DACEE, 0xB2A9DD, 0xD2A8B2,
                   0xE6A17C, 0xE99056, 0xD97D57, 0xBE6B76, 0x9B5B95, 0x754DA8, 0x5642B7, 0x453FC8]
        return (dark ? night : day).map { PanelLight.RGB(hex: $0) }
    }

    static func colors(dark: Bool) -> [PanelLight.RGB] {
        let once = band(dark: dark)
        return once + once + once.prefix(1)
    }

    static func swells() -> [Double] {
        (0...24).map { step in
            let angle = Double(step) / 24 * 2 * .pi
            return 0.72 + 0.2 * sin(angle) + 0.08 * sin(2 * angle + 2)
        }
    }

    static func line(_ away: Double) -> Double {
        let fromLine = abs(away - radius) / 0.42, fromGlow = (away - radius * 0.98) / 1.6
        return min(1.1 * exp(-0.42 * fromLine * fromLine) + 0.3 * exp(-0.5 * fromGlow * fromGlow), 1)
    }

    static func ink(dark: Bool) -> PanelLight.RGB { PanelLight.RGB(hex: dark ? 0xECEBF4 : 0x24253A) }

    static func pill(dark: Bool) -> (color: PanelLight.RGB, alpha: Double) { (PanelGround.gray(1), dark ? 0.1 : 0.6) }

    static func metal(dark: Bool) -> [PanelLight.RGB] {
        (dark ? [0xE6E6EC, 0xC4C4CC, 0x9A9AA4, 0xD8D8DF, 0xA2A2AC] : [0x7D7E92, 0x5C5D70, 0x4B4C60, 0x77788C, 0x3D3E50]).map { PanelLight.RGB(hex: $0) }
    }

    static func flashColor(dark: Bool) -> PanelLight.RGB { dark ? PanelGround.gray(1) : PanelLight.RGB(hex: 0x5B52E6) }

    static func picture(_ color: PanelLight.RGB) -> CGImage? {
        let across = Int((side + 2 * room) * pixels), middle = Double(across) / 2
        return PanelLightPictures.picture(across, across) { column, row in
            (color, line(hypot(Double(column) + 0.5 - middle, Double(row) + 0.5 - middle) / pixels))
        }
    }
}
