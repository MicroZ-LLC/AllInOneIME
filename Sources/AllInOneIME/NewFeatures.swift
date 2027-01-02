import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension NewFeature {
    var spot: SettingsSpot {
        switch self {
        case .translateAsYouType: return .translateAsYouType
        }
    }
}

@MainActor
final class NewFeatures: ObservableObject {
    static let shared = NewFeatures()
    static let key = "newFeatureMarks"

    @Published private(set) var marked: Set<NewFeature> = []

    private let defaults: UserDefaults
    private let now: () -> Date
    private let settingUp: @MainActor () -> Bool
    private let tell: @MainActor (Bool) -> Void
    private var isOn = false
    private var ending: DispatchWorkItem?

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() },
         settingUp: @escaping @MainActor () -> Bool = { StartWindow.isSettingUp(.standard, shownAfterInstall: StartWindow.shownAfterInstall) },
         tell: @escaping @MainActor (Bool) -> Void = NewFeatures.showOutsideSettings) {
        (self.defaults, self.now, self.settingUp, self.tell) = (defaults, now, settingUp, tell)
    }

    nonisolated static func configParsed() {
        DispatchQueue.main.async { MainActor.assumeIsolated { shared.follow(LiveConfig.current) } }
    }

    private static func showOutsideSettings(_ hasNews: Bool) {
        MenuBarIcon.shared.setHasNews(hasNews)
        CandidateView.settingsPlaced = { $0.placeNewDot() }
        CandidateView.settingsSpoken = NewMark.spoken(PanelAccessibility.settingsLabel, hasNews)
    }

    func follow(_ config: Config) {
        let tries = config.tries(.newMarks)
        guard tries || isOn else { return }
        isOn = tries
        refresh()
    }

    func settle(_ feature: NewFeature) {
        guard marked.contains(feature) else { return }
        var marks = kept
        marks.settle(feature.rawValue)
        keep(marks)
        refresh()
    }

    func leads(to page: SettingsPage) -> Bool { marked.contains { $0.spot.page == page } }

    func leads(toSidebar page: SettingsPage) -> Bool { marked.contains { $0.spot.page.sidebarPage == page } }

    private var kept: NewFeatureMarks { NewFeatureMarks(began: defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:]) }

    private func keep(_ marks: NewFeatureMarks) { defaults.set(marks.began, forKey: Self.key) }

    private func refresh() {
        show(isOn ? current() : [])
        refreshWhenTheNextMarkEnds()
    }

    private func current() -> Set<NewFeature> {
        let before = kept
        var marks = before
        marks.start(NewFeature.allCases.map(\.rawValue), freshInstall: settingUp(), at: now())
        if marks != before { keep(marks) }
        return Set(marks.marked(at: now()).compactMap(NewFeature.init(rawValue:)))
    }

    private func show(_ features: Set<NewFeature>) {
        guard features != marked else { return }
        marked = features
        tell(!features.isEmpty)
    }

    private func refreshWhenTheNextMarkEnds() {
        ending?.cancel()
        ending = nil
        let end = marked.compactMap { kept.began[$0.rawValue] }.min()?.addingTimeInterval(NewFeatureMarks.lifetime)
        guard let end else { return }
        let refreshing = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        ending = refreshing
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + max(1, end.timeIntervalSince(now())), execute: refreshing)
    }
}

enum NewMark {
    static let color = NSColor(name: "AllInOneIMENewMark") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? blue(0x5AA7FF) : deep
    }

    static let deep = blue(0x0A6CFF)

    private static func blue(_ hex: Int) -> NSColor {
        let rgb = PanelLight.RGB(hex: hex)
        return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    static var words: String { tr("新功能", "New feature") }

    static func spoken(_ label: String, _ isNew: Bool) -> String { isNew ? label + tr("：", ": ") + words : label }
}

struct NewDot: View {
    var ringed = false

    var body: some View {
        Circle().fill(Color(nsColor: NewMark.color)).frame(width: 8, height: 8)
            .background(Circle().fill(.white).padding(-1.5).opacity(ringed ? 1 : 0))
            .accessibilityHidden(true)
    }
}

final class MenuBarNewDot: NSView {
    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let button = superview as? NSButton, let cell = button.cell as? NSButtonCell else { return }
        let dot = Self.place(in: cell.imageRect(forBounds: button.bounds), flipped: true)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: dot.insetBy(dx: -1, dy: -1)).fill()
        NewMark.deep.setFill()
        NSBezierPath(ovalIn: dot).fill()
    }

    static func place(in mark: NSRect, flipped: Bool) -> NSRect {
        let side = mark.width * 0.36, right = -side * 0.15, up = side * 0.3
        return NSRect(x: mark.maxX - side + right, y: flipped ? mark.minY - up : mark.maxY - side + up, width: side, height: side)
    }

    static func cleared(_ mark: NSImage) -> NSImage {
        NSImage(size: mark.size, flipped: false) { rect in
            mark.draw(in: rect)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: place(in: rect, flipped: false).insetBy(dx: -2, dy: -2)).fill()
            return true
        }
    }
}
