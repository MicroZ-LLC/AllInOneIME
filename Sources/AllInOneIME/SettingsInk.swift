import AppKit
import SwiftUI

extension Color {
    static let quietText = Color(nsColor: CandidateView.quietText)
    static var panelQuiet: Color { Color(nsColor: CandidateView.quietNow) }
    static var panelAccent: Color { Color(nsColor: CandidateView.accentTint) }
    static var panelError: Color { CandidateView.seesThrough ? errorText : .red }
    static var panelWarning: Color { CandidateView.seesThrough ? warningText : .orange }
    static let accentText = ink("AccentText", light: (0, 0.345, 0.84), dark: (0.42, 0.69, 1))
    static let warningText = ink("WarningText", light: (0.6, 0.255, 0), dark: (1, 0.69, 0.455))
    static let errorText = ink("ErrorText", light: (0.7, 0.15, 0.12), dark: (1, 0.604, 0.565))
    static let doneText = ink("DoneText", light: (0.05, 0.43, 0.18), dark: (0.505, 0.788, 0.584))

    private static func ink(_ name: String, light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(
            nsColor: NSColor(name: "AllInOneIME" + name) { appearance in
                let (red, green, blue) = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
            })
    }
}

extension View {
    func quietPrompt(_ prompt: String, shown: Bool, inset: CGFloat = 0) -> some View {
        overlay(alignment: .leading) {
            if shown {
                Text(prompt).foregroundStyle(Color.quietText).lineLimit(1).padding(.leading, inset)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
