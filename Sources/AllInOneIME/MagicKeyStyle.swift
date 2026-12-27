import AllInOneIMEMac
import AppKit
import SwiftUI

extension Color {
    static func magicKey(_ pick: @escaping @Sendable (Bool) -> MagicKeyPalette.RGB) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let rgb = pick(dark)
                return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
            })
    }
}

struct MagicKeyButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .font(.system(size: MagicKeyLayout.buttonFontSize))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, MagicKeyLayout.buttonSidePadding)
            .frame(height: MagicKeyLayout.buttonHeight)
            .background(shape.fill(prominent ? Color.magicKey(MagicKeyPalette.prominentFill) : Color.secondary.opacity(0.15)))
            .overlay(shape.strokeBorder(prominent ? Color.clear : Color.secondary.opacity(0.4), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(shape)
    }
}
