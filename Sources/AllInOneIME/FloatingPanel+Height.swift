import AllInOneIMECore
import AppKit

extension FloatingPanel {
    static let screenMargin: CGFloat = 24

    var height: CGFloat { min(listHeight, heightCap) }

    static func maxPanelHeight(screenVisibleHeight: CGFloat) -> CGFloat {
        max(0, min(maxHeight, screenVisibleHeight - screenMargin))
    }

    static func screen(below anchor: CGRect, in screens: [CGRect]) -> CGRect? {
        let under = CGPoint(x: anchor.midX, y: anchor.minY - 1)
        return screens.first { $0.contains(under) } ?? screens.first { $0.minX <= anchor.midX && anchor.midX < $0.maxX }
    }

    func measured(height: CGFloat) {
        guard height.isFinite else { return }
        guard abs(height - listHeight) > 0.5 else {
            pendingHeight = nil
            return
        }
        let onItsWay = pendingHeight != nil
        pendingHeight = height
        guard !onItsWay else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.takeMeasuredHeight() }
        }
    }

    func takeMeasuredHeight() {
        guard let height = pendingHeight else { return }
        pendingHeight = nil
        listHeight = height
    }

    func placeMeasured(_ window: NSWindow, below anchor: CGRect, visible screens: [CGRect]) {
        window.setFrame(PanelPlacement.below(anchor, size: CGSize(width: Self.width, height: heightCap), visible: screens), display: false)
        window.contentView?.layoutSubtreeIfNeeded()
        takeMeasuredHeight()
        if listHeight <= 0 { log.error("menu bar panel: the widgets weren't measured before it was shown") }
        window.setFrame(PanelPlacement.below(anchor, size: CGSize(width: Self.width, height: height), visible: screens), display: false)
    }
}
