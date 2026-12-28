import AppKit
import SwiftUI

enum SettingsSidebarLook {
    case glass, solid

    init(contrast: ColorSchemeContrast, reduceTransparency: Bool) {
        self = contrast == .increased || reduceTransparency ? .solid : .glass
    }

    var pillFill: NSColor { self == .solid ? .selectedContentBackgroundColor : NSColor(white: 1, alpha: 0.95) }

    var chosenInk: NSColor { self == .solid ? .alternateSelectedControlTextColor : NSColor(white: 0.1, alpha: 1) }
}

struct SettingsGlass: View {
    var sidebar = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if SettingsSidebarLook(contrast: contrast, reduceTransparency: reduceTransparency) == .solid {
            Color(nsColor: .windowBackgroundColor)
        } else {
            DesktopBlur().overlay(veil).overlay(SettingsGlow())
        }
    }

    private var veil: Color {
        guard sidebar else { return Color.settingsBase.opacity(0.9) }
        return scheme == .dark ? .black.opacity(0.5) : .white.opacity(0.3)
    }
}

private struct DesktopBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct SettingsSidebarPill: NSViewRepresentable {
    let page: SettingsPage
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> SettingsSidebarPillAnchor { SettingsSidebarPillAnchor() }

    func updateNSView(_ view: SettingsSidebarPillAnchor, context: Context) {
        view.slides = !reduceMotion
        view.look = SettingsSidebarLook(contrast: contrast, reduceTransparency: reduceTransparency)
        DispatchQueue.main.async { [weak view] in view?.selectionChanged() }
    }

    static func dismantleNSView(_ view: SettingsSidebarPillAnchor, coordinator: ()) { view.detach() }
}

final class SettingsSidebarPillAnchor: NSView {
    static let slide: TimeInterval = 0.25
    private static let slideKey = "slide"

    var slides = true
    var look: SettingsSidebarLook {
        get { pill.look }
        set { pill.look = newValue }
    }
    private let pill = PillView()
    private weak var table: NSTableView?
    private weak var chosenRow: NSView?
    private var highlight: NSKeyValueObservation?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        attach()
    }

    override func layout() {
        super.layout()
        attach()
    }

    private func attach() {
        guard window != nil, let table = sequence(first: self as NSView, next: \.superview).lazy.compactMap({ $0 as? NSTableView }).first,
              table !== self.table else { return }
        detach()
        self.table = table
        keepSystemHighlightOff(in: table)
        table.addSubview(pill, positioned: .below, relativeTo: nil)
        table.postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(selectionChanged), name: NSTableView.selectionDidChangeNotification, object: table)
        center.addObserver(self, selector: #selector(rowsMoved), name: NSView.frameDidChangeNotification, object: table)
        place(sliding: false)
    }

    func detach() {
        NotificationCenter.default.removeObserver(self)
        highlight = nil
        table = nil
        chosenRow = nil
        pill.removeFromSuperview()
    }

    private func keepSystemHighlightOff(in table: NSTableView) {
        table.selectionHighlightStyle = .none
        highlight = table.observe(\.selectionHighlightStyle) { table, _ in
            MainActor.assumeIsolated {
                if table.selectionHighlightStyle != .none { table.selectionHighlightStyle = .none }
            }
        }
    }

    @objc func selectionChanged() { place(sliding: slides) }

    @objc private func rowsMoved() { place(sliding: false) }

    private func place(sliding: Bool) {
        guard let table else { return }
        let row = table.selectedRow
        let wasHidden = pill.isHidden
        pill.isHidden = row < 0
        guard row >= 0 else { return }
        follow(table.rowView(atRow: row, makeIfNecessary: false))
        let frame = table.rect(ofRow: row).insetBy(dx: 10, dy: 1)
        guard frame != pill.frame else { return }
        let shownAt = pill.layer?.presentation()?.position ?? pill.layer?.position
        pill.frame = frame
        pill.layer?.removeAnimation(forKey: Self.slideKey)
        if sliding, !wasHidden, let shownAt { slide(from: shownAt) }
    }

    private func follow(_ row: NSView?) {
        guard row !== chosenRow else { return }
        let center = NotificationCenter.default
        if let chosenRow { center.removeObserver(self, name: NSView.frameDidChangeNotification, object: chosenRow) }
        chosenRow = row
        guard let row else { return }
        row.postsFrameChangedNotifications = true
        center.addObserver(self, selector: #selector(rowsMoved), name: NSView.frameDidChangeNotification, object: row)
    }

    private func slide(from start: CGPoint) {
        let animation = CABasicAnimation(keyPath: "position")
        animation.fromValue = start
        animation.duration = Self.slide
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        pill.layer?.add(animation, forKey: Self.slideKey)
    }

    final class PillView: NSView {
        var look = SettingsSidebarLook.glass {
            didSet { if look != oldValue { needsDisplay = true } }
        }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.cornerRadius = 9
            layer?.cornerCurve = .continuous
            layer?.shadowOpacity = 0.14
            layer?.shadowRadius = 2.5
            layer?.shadowOffset = CGSize(width: 0, height: -1)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override var wantsUpdateLayer: Bool { true }

        override func updateLayer() { layer?.backgroundColor = look.pillFill.cgColor }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension Color {
    static let quietOnSidebarGlass = Color.primary.opacity(0.85)
}
