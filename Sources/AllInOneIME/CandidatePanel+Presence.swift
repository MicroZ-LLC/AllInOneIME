import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import os

extension CandidatePanel {
    static func unhideAppIfHidden() {
        if surroundings.appHidden() { surroundings.unhideApp() }
    }

    @discardableResult
    func restoreLostAlpha() -> Bool {
        guard alphaValue == 0, hiddenPresentation == nil, !Self.invisible else { return false }
        alphaValue = 1
        ignoresMouseEvents = false
        return true
    }

    private func putBack(reorder: Bool) {
        Self.unhideAppIfHidden()
        restoreLostAlpha()
        collectionBehavior = []
        collectionBehavior = Self.behavior
        moveOntoScreen()
        if reorder { orderOut(nil) }
        orderFrontRegardless()
    }

    private func moveOntoScreen() {
        guard let anchor = placed?.anchor, !NSScreen.screens.isEmpty, !staysOnScreen else { return }
        Self.log.notice("candidate box on no screen, or beside a command: placed again for its caret")
        placeBothPanels(at: anchor)
    }

    func resurface() {
        guard isShowing else { return }
        putBack(reorder: false)
        checkPresence()
    }

    func checkPresence() {
        guard !checkingPresence else { return }
        checkingPresence = true
        DispatchQueue.main.async { [weak self] in self?.presence(.first) }
    }

    private enum PresenceStep { case first, again, reordered, fresh }

    private func presence(_ step: PresenceStep) {
        guard isShowing, !Self.invisible, Date() >= Self.presenceIgnoredUntil else {
            if isShowing, !Self.invisible { Self.log.notice("candidate box presence check skipped: given up on it a moment ago") }
            checkingPresence = false
            return
        }
        let surroundings = Self.surroundings
        let server = surroundings.windowServer(windowNumber)
        let absence = Self.absence(appHidden: surroundings.appHidden(), server: server, alpha: alphaValue, frame: frame)
        if absence == nil, server == .unknown, step == .first {
            return DispatchQueue.main.asyncAfter(deadline: .now() + Self.recheckDelay) { [weak self] in self?.presence(.again) }
        }
        guard let absence else {
            if step == .reordered || step == .fresh {
                Self.log.notice("candidate box back on screen (\(step == .fresh ? "a fresh window" : "ordered in again", privacy: .public))")
            }
            checkingPresence = false
            return
        }
        switch step {
        case .first:
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.recheckDelay) { [weak self] in self?.presence(.again) }
        case .again:
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), on the active Space: \(self.isOnActiveSpace, privacy: .public), on all Spaces: \(self.collectionBehavior.contains(.canJoinAllSpaces), privacy: .public); ordered in again")
            putBack(reorder: true)
            DispatchQueue.main.async { [weak self] in self?.presence(.reordered) }
        case .reordered:
            checkingPresence = false
            guard self === Self.shared else {
                return Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), still, after ordering it in again")
            }
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), still, after ordering it in again; a fresh window")
            let fresh = replace()
            fresh.checkingPresence = true
            DispatchQueue.main.async { [weak fresh] in fresh?.presence(.fresh) }
        case .fresh:
            checkingPresence = false
            Self.presenceIgnoredUntil = Date().addingTimeInterval(600)
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), even in a fresh window")
        }
    }

    static func displayReturned(_ event: Notification.Name) {
        guard presenceIgnoredUntil > Date() else { return }
        presenceIgnoredUntil = .distantPast
        log.notice("candidate box: \(event.rawValue, privacy: .public), its presence checked again")
    }

    @discardableResult
    func replace() -> CandidatePanel {
        let fresh = CandidatePanel(view: view)
        fresh.appearance = appearance
        (fresh.alphaValue, fresh.ignoresMouseEvents) = (alphaValue, ignoresMouseEvents)
        (fresh.hiddenPresentation, fresh.placed) = (hiddenPresentation, placed)
        (fresh.onPresent, fresh.onReplace) = (onPresent, onReplace)
        fresh.setFrame(frame, display: true)
        if isVisible { fresh.orderFrontRegardless() }
        pendingHide?.cancel()
        pendingHide = nil
        (onPresent, onReplace, screenEvents) = (nil, nil, nil)
        orderOut(nil)
        if Self.shared === self { Self.shared = fresh }
        fresh.onReplace?(fresh)
        fresh.onPresent?()
        return fresh
    }

    static func absence(appHidden: Bool, server: WindowServerView, alpha: CGFloat, frame: NSRect,
                        screens: [NSRect] = NSScreen.screens.map(\.frame)) -> Absence? {
        if appHidden { return .hiddenApp }
        if alpha == 0 { return .transparent }
        switch server {
        case .missing: return .windowServerOff
        case .unknown: return nil
        case let .window(onScreen, serverAlpha, serverFrame):
            if !onScreen { return .windowServerOff }
            if serverAlpha < 0.01 { return .transparent }
            if !screens.isEmpty, !screens.contains(where: { $0.intersects(serverFrame) }) { return .frame }
            return serverFrame.intersects(frame) ? nil : .frame
        }
    }

    enum Absence: String {
        case hiddenApp = "hidden app"
        case windowServerOff = "window server off"
        case transparent = "alpha 0"
        case frame = "frame"
    }

    enum WindowServerView: Equatable {
        case missing
        case unknown
        case window(onScreen: Bool, alpha: CGFloat, frame: NSRect)
    }

    struct Surroundings {
        var appHidden: () -> Bool = { NSApp.isHidden }
        var unhideApp: () -> Void = { NSApp.unhideWithoutActivation() }
        var windowServer: (Int) -> WindowServerView = { CandidatePanel.windowServerView(of: $0) }
    }

    static func windowServerView(of number: Int) -> WindowServerView {
        guard number > 0 else { return .missing }
        var ids: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: UInt(number))]
        guard let list = CFArrayCreate(nil, &ids, 1, nil),
              let windows = CGWindowListCreateDescriptionFromArray(list) as? [[String: Any]] else { return .unknown }
        guard let window = windows.first(where: { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == number }) else {
            return .missing
        }
        guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), !rect.isEmpty else { return .unknown }
        let onScreen = (window[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
        let alpha = (window[kCGWindowAlpha as String] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 1
        let top = NSScreen.screens.first?.frame.maxY ?? rect.maxY
        return .window(onScreen: onScreen, alpha: alpha, frame: NSRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height))
    }
}
