import CoreGraphics
import Foundation

public enum MagicKeyLayout {
    public static let cardGap: CGFloat = 16
    public static let cardKeyHeight: CGFloat = 72
    public static let platePadding: CGFloat = 0
    public static let plateRadius: CGFloat = cardKeyHeight * 0.1 + platePadding * 0.5
    public static let cardExampleKeyHeight: CGFloat = 22
    public static let popoverWidth: CGFloat = 440
    public static let popoverPadding: CGFloat = 14
    public static let popoverBottomPadding: CGFloat = 16
    public static let recorderHeight: CGFloat = 40
    public static let recorderKeyHeight: CGFloat = 26
    public static let recommendedKeyHeight: CGFloat = 20
    public static let buttonHeight: CGFloat = 24
    public static let buttonFontSize: CGFloat = 13
    public static let buttonSidePadding: CGFloat = 12
    public static let buttonGap: CGFloat = 8
    public static let problemFontSize: CGFloat = 12
    public static let footerFontSize: CGFloat = 11
    public static let popoverLineWidth: CGFloat = popoverWidth - 2 * popoverPadding
    public static let popoverWarningLineWidth: CGFloat = popoverLineWidth - 20
    public static let cardLineWidth: CGFloat = 392
    public static let slotHeight: CGFloat = 16

    public static func keyGap(height: CGFloat) -> CGFloat { max(2, height * 8 / 52) }
    public static func keyWidth(height: CGFloat, isSpace: Bool) -> CGFloat { isSpace ? 3 * height : height }
}
