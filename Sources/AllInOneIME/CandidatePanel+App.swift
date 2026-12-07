import AppKit

// What of the panel only the input method uses: kept out of CandidatePanel.swift, which is over the size limit
// (Scripts/oversized-files.txt) and which the panel's tests compile on their own, with CommandIcons.swift and
// LiveSettings.swift.

extension CandidatePanel {
    /// Our other windows on screen where the panel is: none while it shows rows (spec 0: one thing at the caret at a
    /// time; a notice is the panel's own, on its footer then), which the self-test checks.
    var overlapping: [NSWindow] {
        NSApp.windows.filter { $0 !== self && $0.isVisible && $0.frame.intersects(frame) }
    }
}

extension CandidateView {
    /// The icons of `paths` came in for rows drawn with the symbol: every panel showing one draws it again.
    static func itemIconsCameIn(_ paths: Set<String>) {
        NotificationCenter.default.post(name: itemIconsLoaded, object: nil, userInfo: ["paths": paths])
    }
}
