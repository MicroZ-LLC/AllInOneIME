import AllInOneIMEMac
import AppKit
import SwiftUI

final class DashboardWindow: NSPanel {
    var onExit: () -> Void = {}
    var escapeKey: (any EscapeKey)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: FloatingPanel.width, height: FloatingPanel.maxHeight),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        title = "AllInOneIME"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onExit() }

    override func orderFrontRegardless() {
        super.orderFrontRegardless()
        if !isKeyWindow { holdEscape() }
    }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        escapeKey?.letGo()
    }

    override func becomeKey() {
        super.becomeKey()
        escapeKey?.letGo()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { holdEscape() }
    }

    private func holdEscape() { escapeKey?.take { [weak self] in self?.onExit() } }
}

final class DashboardHostingView: NSHostingView<FloatingPanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension FloatingPanel {
    func escape() {
        if searchesTasks { taskQuery = "" } else { closeDropDown() }
    }

    private var searchesTasks: Bool {
        switch tasks {
        case .loading: return !taskQuery.isEmpty
        case let .list(rows): return !rows.isEmpty && !taskQuery.isEmpty
        case .notInstalled, .failed: return false
        }
    }

    func closingOnEscape() -> FloatingPanel {
        prepareWindow = { $0.escapeKey = EscapeHotKey() }
        return self
    }

    func pressed(_ event: NSEvent, whileBelow icon: CGRect) {
        guard droppedDown, event.window !== window, !MenuBarIcon.shared.owns(event), !Self.isOnIcon(event, icon) else { return }
        closeDropDown()
    }

    private static func isOnIcon(_ event: NSEvent, _ icon: CGRect) -> Bool {
        event.window == nil && icon.insetBy(dx: -1, dy: -1).contains(event.locationInWindow)
    }
}
