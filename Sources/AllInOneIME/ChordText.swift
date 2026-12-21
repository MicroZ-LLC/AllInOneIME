import AllInOneIMEMac
import AppKit
import SwiftUI

struct ChordText: View {
    let sentence: String
    let style: NSFont.TextStyle

    init(_ sentence: String, style: NSFont.TextStyle) {
        self.sentence = sentence
        self.style = style
    }

    private var font: Font {
        switch style {
        case .caption1: return .caption
        case .callout: return .callout
        default: return .body
        }
    }

    var body: some View {
        ChordInlineText.text(sentence, fontSize: NSFont.preferredFont(forTextStyle: style).pointSize)
            .font(font)
            .accessibilityLabel(ChordInlineText.spoken(sentence, language: UIText.language))
    }
}
