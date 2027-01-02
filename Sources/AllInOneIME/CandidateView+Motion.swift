import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func updateMotion() {
        updateShimmer()
        placeLights()
        placeVoiceBars(status: statusFrame)
        updateSettingsToolTip()
    }

    func updateShimmer() {
        let bars = skeletons.map(\.bar).filter { $0.width > 0 && rowsClip?.contains($0) ?? true }
        guard !bars.isEmpty, !Self.reducesMotion else {
            shimmer?.removeFromSuperview()
            shimmer = nil
            return
        }
        let area = bars.reduce(bars[0]) { $0.union($1) }
        let view = shimmer ?? ShimmerView()
        if shimmer == nil {
            addSubview(view)
            shimmer = view
        }
        view.frame = area
        view.update(bars: bars.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) }, dark: isDark)
    }
}
