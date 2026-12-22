import CoreGraphics
import Foundation

public enum MagicKeyLayout {
    public static let cardKeyArea: CGFloat = 230
    public static let cardKeyHeight: CGFloat = 52
    public static let cardExampleKeyHeight: CGFloat = 22
    public static let popoverWidth: CGFloat = 440
    public static let popoverPadding: CGFloat = 14
    public static let popoverBottomPadding: CGFloat = 16
    public static let characterKeySize: CGFloat = 34
    public static let tileGap: CGFloat = 10
    public static let characterTileMinWidth: CGFloat = 58
    public static let tileSidePadding: CGFloat = 12
    public static let recorderHeight: CGFloat = 40
    public static let recorderKeyHeight: CGFloat = 26
    public static let recommendedKeyHeight: CGFloat = 20
    public static let buttonHeight: CGFloat = 24
    public static let buttonFontSize: CGFloat = 13
    public static let buttonSidePadding: CGFloat = 12
    public static let buttonGap: CGFloat = 8
    public static let problemFontSize: CGFloat = 12
    public static let footerFontSize: CGFloat = 11
    public static let caretWidth: CGFloat = 1.5
    public static let caretHeight: CGFloat = 16
    public static let dimmedOpacity: Double = 0.4
    public static let popoverLineWidth: CGFloat = popoverWidth - 2 * popoverPadding
    public static let popoverWarningLineWidth: CGFloat = popoverLineWidth - 20
    public static let cardLineWidth: CGFloat = 392
    public static let slotHeight: CGFloat = 16
    public static let cardTextTop: CGFloat = 2

    public static let caretBlink: TimeInterval = 0.53

    public static func caretVisible(elapsed: TimeInterval) -> Bool {
        guard elapsed >= caretBlink else { return true }
        let ticks = Int((elapsed / caretBlink + 1e-6).rounded(.down))
        return ticks % 2 == 0
    }

    public static func keyWidth(height: CGFloat, isSpace: Bool) -> CGFloat { isSpace ? 3 * height : height }
}
