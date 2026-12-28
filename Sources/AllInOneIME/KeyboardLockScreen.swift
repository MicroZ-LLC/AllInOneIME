import AllInOneIMEMac
import AppKit
import Combine
import SwiftUI

@MainActor
final class KeyboardLockScreen: ObservableObject {
    static let shared = KeyboardLockScreen()
    private static let fading: TimeInterval = 0.25
    static var lockFromCommand: @MainActor () -> Void = { shared.lockKeyboard() }

    @Published fileprivate private(set) var card: KeyboardLockCard?

    private let lock = KeyboardLock(mac: .live)
    private var shields: [NSPanel] = []
    private var stageChange: AnyCancellable?
    private var screenChange: NSObjectProtocol?
    private var closing: DispatchWorkItem?

    var isShowing: Bool { card != nil }

    func lockKeyboard() {
        FloatingPanel.shared.closeDropDown()
        if stageChange == nil {
            stageChange = lock.$stage.dropFirst().sink { stage in
                MainActor.assumeIsolated { KeyboardLockScreen.shared.follow(stage) }
            }
        }
        lock.lock()
    }

    fileprivate func unlock() { lock.unlock() }

    private func follow(_ stage: KeyboardLock.Stage) {
        switch stage {
        case let .locked(seconds): show(.locked(secondsLeft: seconds))
        case let .refused(refusal):
            log.notice("keyboard lock: refused, \(String(describing: refusal), privacy: .public)")
            show(.refused(refusal))
            drawNow()
        case .off:
            if case .locked = card { open() } else { hide() }
            drawNow()
        }
    }

    private func drawNow() {
        for shield in shields {
            shield.contentView?.needsLayout = true
            shield.layoutIfNeeded()
            shield.displayIfNeeded()
        }
        CATransaction.flush()
    }

    private func show(_ next: KeyboardLockCard) {
        closing?.cancel()
        closing = nil
        let before = card
        card = next
        if before == .opening { cover() }
        guard before == nil else { return keepShowing() }
        CandidatePanel.unhideAppIfHidden()
        cover()
        screenChange = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                              object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardLockScreen.shared.screensChanged() }
        }
        log.notice("keyboard lock: shown")
    }

    private func keepShowing() {
        CandidatePanel.unhideAppIfHidden()
        for shield in shields {
            (shield.alphaValue, shield.ignoresMouseEvents) = (1, false)
            if !shield.isVisible { shield.orderFrontRegardless() }
        }
    }

    private func open() {
        card = .opening
        shields.forEach { $0.ignoresMouseEvents = true }
        after(KeyboardLockPicture.opening) { screen in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.fading
                screen.shields.forEach { $0.animator().alphaValue = 0 }
            }
            screen.after(Self.fading) { $0.hide() }
        }
    }

    private func after(_ delay: TimeInterval, _ work: @escaping @MainActor (KeyboardLockScreen) -> Void) {
        let item = DispatchWorkItem { MainActor.assumeIsolated { work(KeyboardLockScreen.shared) } }
        closing = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func screensChanged() {
        if NSScreen.screens.isEmpty { return lock.unlock() }
        if case .opening = card { return }
        if isShowing { cover() }
    }

    private func cover() {
        let before = shields
        shields = NSScreen.screens.map(KeyboardLockShield.init)
        shields.forEach { $0.orderFrontRegardless() }
        before.forEach { $0.orderOut(nil) }
    }

    private func hide() {
        screenChange.map(NotificationCenter.default.removeObserver)
        (screenChange, closing, card) = (nil, nil, nil)
        shields.forEach { $0.orderOut(nil) }
        shields = []
        lock.coverIsGone()
        log.notice("keyboard lock: gone")
    }
}

private extension KeyboardLock.Mac {
    static var live: Self {
        Self(allowsAccessibility: { AXIsProcessTrusted() }, guardsPassword: { SecureInput.isOn }, holdKeys: { KeyboardLockTap.opened() },
             watchForHangs: { HangWatch() }, capsLockIsOn: { CapsLockKey.isOn() }, setCapsLock: { CapsLockKey.setLock($0) },
             uptime: { ProcessInfo.processInfo.systemUptime })
    }
}

private final class KeyboardLockShield: NSPanel {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: CandidatePanel.shared.level.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = KeyboardLockHostingView(rootView: KeyboardLockScreenView())
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct KeyboardLockScreenView: View {
    @ObservedObject private var screen = KeyboardLockScreen.shared

    var body: some View {
        if let card = screen.card { KeyboardLockView(card: card, unlock: screen.unlock, close: screen.unlock) }
    }
}

private final class KeyboardLockHostingView: NSHostingView<KeyboardLockScreenView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension AllInOneIMEInputController {
    @MainActor
    func addingKeyboardLock(to menu: NSMenu) -> NSMenu {
        let item = NSMenuItem(title: KeyboardLockText.menuItem, action: #selector(lockKeyboard(_:)), keyEquivalent: "")
        item.target = self
        let report = menu.items.firstIndex { $0.action == #selector(reportIssue(_:)) } ?? menu.items.count
        menu.insertItem(item, at: report)
        return menu
    }

    @objc func lockKeyboard(_ sender: Any?) {
        MainActor.assumeIsolated {
            KeyboardLockScreen.shared.lockKeyboard()
        }
    }

    func lockKeyboardOnceDone() {
        DispatchQueue.main.async { MainActor.assumeIsolated { KeyboardLockScreen.lockFromCommand() } }
    }
}
