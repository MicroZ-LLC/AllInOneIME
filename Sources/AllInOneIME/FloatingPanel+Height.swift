import AllInOneIMECore
import AppKit

// MARK: - The window's height

extension FloatingPanel {
    /// What it leaves free of its screen's visible height (under the menu bar, above the Dock): its gap under the icon,
    /// and some room above the Dock.
    static let screenMargin: CGFloat = 24

    /// The window's height now: the widgets', measured, up to `heightCap`.
    var height: CGFloat { min(listHeight, heightCap) }

    /// The most the panel is tall on a screen whose visible part (under the menu bar, above the Dock) is
    /// `screenVisibleHeight` tall: `maxHeight`, or that less `screenMargin` on a shorter screen, so the Dock never covers
    /// its end.
    static func maxPanelHeight(screenVisibleHeight: CGFloat) -> CGFloat {
        max(0, min(maxHeight, screenVisibleHeight - screenMargin))
    }

    /// The visible frame of the screen the icon at `anchor` is on: the one right under it, else the one beside it.
    static func screen(below anchor: CGRect, in screens: [CGRect]) -> CGRect? {
        let under = CGPoint(x: anchor.midX, y: anchor.minY - 1)
        return screens.first { $0.contains(under) } ?? screens.first { $0.minX <= anchor.midX && anchor.midX < $0.maxX }
    }

    /// The view measured the widgets `height` tall as it laid them out (`FloatingPanelView`): taken as `listHeight`, the
    /// window resized to it, on a later turn of the main queue, the last one measured by then; never inside the SwiftUI
    /// update that measured it (0.7.8's hang: a window's geometry changed inside SwiftUI's update can raise there, with
    /// SwiftUI's lock held). A height that isn't a number, or within half a point of the one now, changes nothing (and
    /// one measured before it, not taken yet, is dropped). Dropping down, `placeMeasured` takes it at once.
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

    /// The height measured last (`measured(height:)`), if one is waiting, taken now.
    func takeMeasuredHeight() {
        guard let height = pendingHeight else { return }
        pendingHeight = nil
        listHeight = height
    }

    /// `window`, about to drop down below `anchor` (`screens`: the screens' visible frames), at the widgets' height before
    /// it's shown: laid out at the most it may be tall (the view measures the widgets as it lays them out), the height it
    /// measured taken at once, not on a later turn as once it's shown (`measured(height:)`), then sized to it.
    func placeMeasured(_ window: NSWindow, below anchor: CGRect, visible screens: [CGRect]) {
        window.setFrame(PanelPlacement.below(anchor, size: CGSize(width: Self.width, height: heightCap), visible: screens), display: false)
        window.contentView?.layoutSubtreeIfNeeded()
        takeMeasuredHeight()
        if listHeight <= 0 { log.error("menu bar panel: the widgets weren't measured before it was shown") }
        window.setFrame(PanelPlacement.below(anchor, size: CGSize(width: Self.width, height: height), visible: screens), display: false)
    }
}
