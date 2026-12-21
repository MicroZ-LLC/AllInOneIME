import AppKit

public enum MagicKeyLayout {
    public static let cardKeyArea: CGFloat = 180
    public static let cardKeyHeight: CGFloat = 52
    public static let cardExampleKeyHeight: CGFloat = 22
    public static let popoverWidth: CGFloat = 440
    public static let popoverPadding: CGFloat = 14
    public static let popoverBottomPadding: CGFloat = 16
    public static let characterKeySize: CGFloat = 34
    public static let tileGap: CGFloat = 10
    public static let noneTileMinWidth: CGFloat = 58
    public static let tileSidePadding: CGFloat = 12
    public static let recorderWidth: CGFloat = 240
    public static let recorderHeight: CGFloat = 40
    public static let recorderKeyHeight: CGFloat = 26
    public static let recommendedKeyHeight: CGFloat = 20
    public static let buttonHeight: CGFloat = 24
    public static let buttonFontSize: CGFloat = 13
    public static let buttonSidePadding: CGFloat = 12
    public static let buttonGap: CGFloat = 8
    public static let problemFontSize: CGFloat = 12
    public static let footerFontSize: CGFloat = 11

    public static func keyWidth(height: CGFloat, isSpace: Bool) -> CGFloat { isSpace ? 2 * height : height }

    public static func characterTileWidth(labels: [String]) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 10)
        let widest = labels.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return max(noneTileMinWidth, widest.rounded(.up) + 2 * tileSidePadding)
    }
}
