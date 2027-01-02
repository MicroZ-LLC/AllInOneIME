import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Combine
import SwiftUI

final class VoiceModePanel: NSPanel {
    static let placeKey = "voiceModePlace"
    private static let gap: CGFloat = 12
    private let content: VoiceModeContent
    private var place: CGPoint?
    private var screens: NSObjectProtocol?

    init(controller: VoiceModeController) {
        content = VoiceModeContent(controller: controller)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 60, height: 40), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        (isOpaque, backgroundColor, hasShadow) = (false, .clear, true)
        (hidesOnDeactivate, isFloatingPanel, becomesKeyOnlyIfNeeded, isReleasedWhenClosed) = (false, true, true, false)
        level = .statusBar
        collectionBehavior = CandidatePanel.behavior
        contentView = CandidatePanel.glass(around: content)
        place = (UserDefaults.standard.array(forKey: Self.placeKey) as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        content.resized = { [weak self] in self?.settle() }
        content.button.dragged = { [weak self] in self?.move(by: $0) }
        content.button.dropped = { [weak self] in self?.keepPlace() }
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                                         queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settle() }
        }
        settle()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    deinit { if let screens { NotificationCenter.default.removeObserver(screens) } }

    private func settle() {
        let size = content.wantedSize
        let bottom = place ?? NSScreen.main.map { CGPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.minY + Self.gap) } ?? .zero
        let screen = NSScreen.screens.first { $0.frame.contains(bottom) } ?? NSScreen.main
        guard let area = screen?.visibleFrame, size.width > 0 else { return }
        let x = min(max(bottom.x - content.lightWidth / 2, area.minX), max(area.maxX - size.width, area.minX))
        let y = min(max(bottom.y, area.minY), max(area.maxY - size.height, area.minY))
        setFrame(NSRect(origin: CGPoint(x: x, y: y), size: size), display: true)
    }

    private func move(by distance: CGVector) {
        setFrameOrigin(CGPoint(x: frame.minX + distance.dx, y: frame.minY + distance.dy))
        place = CGPoint(x: frame.minX + content.lightWidth / 2, y: frame.minY)
    }

    private func keepPlace() {
        guard let place else { return }
        UserDefaults.standard.set([place.x, place.y], forKey: Self.placeKey)
        settle()
    }
}

final class VoiceModeContent: NSView {
    let button: VoiceModeButton
    var resized: () -> Void = {}
    private let extras: VoiceModeExtrasHost
    private var extrasWidth: CGFloat = 0
    private let controller: VoiceModeController
    private var follows: AnyCancellable?

    init(controller: VoiceModeController) {
        self.controller = controller
        button = VoiceModeButton(pressed: { controller.press() })
        extras = VoiceModeExtrasHost(rootView: VoiceModeExtras(controller: controller, sized: { _ in }))
        super.init(frame: .zero)
        [button, extras].forEach(addSubview)
        button.line.widthChanged = { [weak self] _ in self?.resized() }
        extras.sizingOptions = []
        extras.rootView = VoiceModeExtras(controller: controller) { [weak self] in self?.extrasSized($0) }
        follows = controller.$mode.combineLatest(controller.$isPlacing).sink { [weak self] in self?.button.show($0, isPlacing: $1) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    var lightWidth: CGFloat { button.line.wantedWidth }
    var wantedSize: NSSize { NSSize(width: lightWidth + extrasWidth, height: button.line.intrinsicContentSize.height) }

    private func extrasSized(_ width: CGFloat) {
        guard width != extrasWidth else { return }
        extrasWidth = width
        needsLayout = true
        DispatchQueue.main.async { [weak self] in self?.resized() }
    }

    override func layout() {
        super.layout()
        let extra = min(extrasWidth, bounds.width)
        button.frame = NSRect(x: 0, y: 0, width: bounds.width - extra, height: bounds.height)
        extras.frame = NSRect(x: bounds.width - extra, y: 0, width: extra, height: bounds.height)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func mouseEntered(with event: NSEvent) { controller.isPointedAt = true }

    override func mouseExited(with event: NSEvent) { controller.isPointedAt = false }
}

final class VoiceModeButton: NSView {
    let line = VoiceLineView(frame: .zero)
    var dragged: (CGVector) -> Void = { _ in }
    var dropped: () -> Void = {}
    private static let slack = 3.0
    private let pressed: () -> Void
    private var grabbed: CGPoint?
    private var isDragging = false

    init(pressed: @escaping () -> Void) {
        self.pressed = pressed
        super.init(frame: .zero)
        line.autoresizingMask = [.width, .height]
        line.level = { VoiceLevel.current }
        addSubview(line)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ mode: VoiceMode, isPlacing: Bool) {
        line.look = VoiceLook(stage: isPlacing ? .settling : Self.stage(mode.phase), text: mode.text)
        setAccessibilityLabel(mode.phase == .listening ? tr("说完了", "Done talking") : tr("开始说话", "Start talking"))
        setAccessibilityValue(mode.text)
    }

    private static func stage(_ phase: VoiceMode.Phase) -> VoiceLook.Stage {
        switch phase {
        case .ready, .failed: .idle
        case .listening: .hearing
        case .finishing: .settling
        case .placed: .placed
        case .unsure, .kept: .kept
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func accessibilityPerformPress() -> Bool {
        pressed()
        return true
    }

    override func mouseDown(with event: NSEvent) { (grabbed, isDragging) = (NSEvent.mouseLocation, false) }

    override func mouseDragged(with event: NSEvent) {
        guard let from = grabbed else { return }
        let here = NSEvent.mouseLocation, distance = CGVector(dx: here.x - from.x, dy: here.y - from.y)
        guard isDragging || hypot(distance.dx, distance.dy) > Self.slack else { return }
        (grabbed, isDragging) = (here, true)
        dragged(distance)
    }

    override func mouseUp(with event: NSEvent) {
        guard grabbed != nil else { return }
        grabbed = nil
        if isDragging { dropped() } else { pressed() }
    }
}

final class VoiceModeExtrasHost: NSHostingView<VoiceModeExtras> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct VoiceModeExtras: View {
    @ObservedObject var controller: VoiceModeController
    let sized: (CGFloat) -> Void

    private var mode: VoiceMode { controller.mode }

    var body: some View {
        HStack(spacing: 8) {
            if case let .failed(message) = mode.phase {
                Text(message).lineLimit(2).frame(maxWidth: 320).fixedSize(horizontal: message.count < 24, vertical: true)
            }
            buttons
        }
        .buttonStyle(.plain)
        .padding(.trailing, isShown ? 14 : 0)
        .frame(height: isShown ? 40 : 0)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sized($0) }
    }

    private var isShown: Bool {
        switch mode.phase {
        case _ where controller.isPlacing: false
        case .unsure, .kept, .failed: true
        case .ready, .listening, .finishing, .placed: controller.isPointedAt
        }
    }

    @ViewBuilder private var buttons: some View {
        switch mode.phase {
        case _ where controller.isPlacing: EmptyView()
        case .ready:
            if controller.isPointedAt, mode.copyable.isEmpty {
                cross(tr("关闭语音模式", "Close Voice Mode")) { controller.setOpen(false) }
            } else if controller.isPointedAt {
                copyButtons
            }
        case .listening, .finishing:
            if controller.isPointedAt { cross(tr("不要这段", "Discard this")) { controller.discard() } }
        case .placed:
            if controller.isPointedAt { copyButtons }
        case .unsure, .kept, .failed:
            if !mode.text.isEmpty {
                if mode.phase == .kept || mode.phase == .unsure { Button(tr("放进输入框", "Put in Field")) { controller.putKept() } }
                copyButtons
            }
        }
    }

    @ViewBuilder private var copyButtons: some View {
        Button(tr("复制", "Copy")) { controller.copy() }
        cross(tr("不要这段", "Discard this")) { controller.discard() }
    }

    private func cross(_ says: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "xmark") }.accessibilityLabel(says).help(says)
    }
}
