import AppKit

extension CandidatePanel {
    var overlapping: [NSWindow] {
        NSApp.windows.filter { $0 !== self && $0.isVisible && $0.frame.intersects(frame) }
    }
}

extension CandidateView {
    static func itemIconsCameIn(_ paths: Set<String>) {
        NotificationCenter.default.post(name: itemIconsLoaded, object: nil, userInfo: ["paths": paths])
    }
}
