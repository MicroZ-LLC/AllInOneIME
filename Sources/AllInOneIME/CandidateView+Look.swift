import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    struct Icon: Equatable {
        var symbol: String
        var color: NSColor
        var emoji: String? = nil
        var image: String? = nil
        var item: String? = nil, tone: IconToken.Color? = nil
    }

    typealias Chip = PanelModel.Chip
    typealias ChipPart = PanelModel.ChipPart

    enum Metrics {
        static let padding: CGFloat = 6
        static let rowInsetX: CGFloat = 8
        static let rowInsetY: CGFloat = 5
        static let labelGap: CGFloat = 10
        static let maxTextWidth: CGFloat = 520
        static let minWidth: CGFloat = 280
        static let cornerRadius: CGFloat = 18
        static let rowRadius: CGFloat = 12
        static let footerGap: CGFloat = 7
        static let screenMargin: CGFloat = 8
        static let keycapSize: CGFloat = 20
        static let keycapRadius: CGFloat = 6
        static let labelWidth: CGFloat = keycapSize
        static let iconSize: CGFloat = 20
        static let iconGap: CGFloat = 8
        static let textInsetX: CGFloat = padding + rowInsetX + labelWidth + labelGap
        static let cellLabelGap: CGFloat = 6
        static let cellSpacing: CGFloat = 4
        static let cellLineSpacing: CGFloat = 2
        static let ruleClearance: CGFloat = 5
        static let descriptionGap: CGFloat = 6
        static let maxRowWidth: CGFloat = 600
        static let maxCellTextWidth: CGFloat = 280
        static let chipInsetX: CGFloat = 8
        static let chipInsetY: CGFloat = 3
        static let chipGap: CGFloat = 4
        static let trailingGap: CGFloat = 14
        static let tagInsetX: CGFloat = 7
        static let tagHeight: CGFloat = 19
        static let smallKeycapHeight: CGFloat = 17
        static let hintGap: CGFloat = 14
        static let headerRowGap: CGFloat = 5
        static let handoffInsetX: CGFloat = 4
        static let handoffInsetY: CGFloat = 3
        static let handoffGap: CGFloat = 6
        static let handoffTitleGap: CGFloat = 2
        static let pillHeight: CGFloat = 24
        static let pillInsetX: CGFloat = 8
        static let pillGap: CGFloat = 6
        static let stripGap: CGFloat = 3
        static let skeletonBars: [CGFloat] = [0.82, 0.64, 0.74]
        static let skeletonBarHeight: CGFloat = 10
    }

    enum Fonts {
        static let candidate = NSFont.systemFont(ofSize: 16)
        static let english = NSFont.systemFont(ofSize: 15)
        static let chinese = NSFont.systemFont(ofSize: 14)
        static let selectedCandidate = NSFont.systemFont(ofSize: 16, weight: .medium)
        static let selectedEnglish = NSFont.systemFont(ofSize: 15, weight: .medium)
        static let selectedChinese = NSFont.systemFont(ofSize: 14, weight: .medium)
        static let comment = NSFont.systemFont(ofSize: 12)
        static let secondLine = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        static let label = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        static let status = NSFont.systemFont(ofSize: 13)
        static let footer = NSFont.systemFont(ofSize: 12)
        static let detail = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        static let key = NSFont.systemFont(ofSize: 11, weight: .medium)
        static let chip = NSFont.systemFont(ofSize: 13, weight: .medium)
        static let tag = NSFont.systemFont(ofSize: 12, weight: .medium)
        static let action = NSFont.systemFont(ofSize: 12, weight: .medium)
        static let value = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .semibold)
        static let lead = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        static let pill = NSFont.systemFont(ofSize: 14)
        static let pillLabel = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        static let handoff = NSFont.systemFont(ofSize: 13)

        static func text(for kind: PanelModel.Row.Kind, selected: Bool = false) -> NSFont {
            switch kind {
            case .candidate: return selected ? selectedCandidate : candidate
            case .original: return selected ? selectedChinese : chinese
            case .translation: return selected ? selectedEnglish : english
            }
        }
    }

    static let background = NSColor(name: "AllInOneIMEPanelBackground") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 17 / 255, green: 19 / 255, blue: 27 / 255, alpha: 0.98) : NSColor(white: 0.995, alpha: 0.98)
    }

    static var increasesContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }

    struct RowLayout {
        var frame: NSRect
        var textFrame: NSRect
        var labelFrame: NSRect
        var iconFrame: NSRect?
        var cut: CGFloat?
        var lineMidY: CGFloat
        var header = false
        var drawn: PanelModel.Row?
        var parts: RowParts?
    }
}
