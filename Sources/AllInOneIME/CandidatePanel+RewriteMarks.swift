import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static let rewriteWarning = NSColor(name: "AllInOneIMERewriteWarning") { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let white = dark ? 0.16 : 0.995
        let ink = MagicKeyPalette.legible(MagicKeyPalette.warning(dark: dark),
                                          on: [MagicKeyPalette.RGB(red: white, green: white, blue: white)], minimum: 4.5, dark: dark)
        return NSColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
    }

    static func underline(_ text: NSMutableAttributedString, of said: String, marks: PanelModel.RowMarks?) {
        guard let marks else { return }
        for changed in marks.changed {
            guard let range = utf16Range(changed, in: said) else { continue }
            text.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue,
                                .underlineColor: NSColor.labelColor.withAlphaComponent(0.45)], range: range)
        }
        for warned in marks.warned {
            guard let range = utf16Range(warned, in: said) else { continue }
            text.addAttributes([.foregroundColor: rewriteWarning, .underlineStyle: NSUnderlineStyle.single.rawValue,
                                .underlineColor: rewriteWarning], range: range)
        }
    }

    static func rewriteNote(_ row: PanelModel.Row) -> NSAttributedString? {
        guard let note = row.marks?.note, !note.isEmpty else { return nil }
        return NSAttributedString(string: "\u{00A0}\u{00A0}" + note,
                                  attributes: [.font: Fonts.comment, .foregroundColor: rewriteWarning])
    }
}
