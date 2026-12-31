import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

final class VoiceModePanel: NSPanel {
    static let placeKey = "voiceModePlace"
    private static let gap: CGFloat = 12
    private let host: FirstClickHost
    private var place: CGPoint?
    private var isPlacing = false
    private var screens: NSObjectProtocol?

    init(controller: VoiceModeController) {
        host = FirstClickHost(rootView: VoiceModeView(controller: controller))
        super.init(contentRect: NSRect(x: 0, y: 0, width: 60, height: 40), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        (isOpaque, backgroundColor, hasShadow) = (false, .clear, true)
        (hidesOnDeactivate, isFloatingPanel, becomesKeyOnlyIfNeeded, isReleasedWhenClosed) = (false, true, true, false)
        level = .statusBar
        collectionBehavior = CandidatePanel.behavior
        isMovableByWindowBackground = true
        contentView = CandidatePanel.glass(around: host)
        place = (UserDefaults.standard.array(forKey: Self.placeKey) as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        host.resized = { [weak self] in self?.settle() }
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
        let size = host.fittingSize
        let bottom = place ?? NSScreen.main.map { CGPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.minY + Self.gap) } ?? .zero
        let screen = NSScreen.screens.first { $0.frame.contains(bottom) } ?? NSScreen.main
        guard let area = screen?.visibleFrame, size.width > 0 else { return }
        let x = min(max(bottom.x - size.width / 2, area.minX), max(area.maxX - size.width, area.minX))
        let y = min(max(bottom.y, area.minY), max(area.maxY - size.height, area.minY))
        isPlacing = true
        setFrame(NSRect(origin: CGPoint(x: x, y: y), size: size), display: true)
        isPlacing = false
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        keepPlace()
    }

    override func performDrag(with event: NSEvent) {
        super.performDrag(with: event)
        keepPlace()
    }

    private func keepPlace() {
        let moved = CGPoint(x: frame.midX, y: frame.minY)
        guard !isPlacing, moved != place else { return }
        place = moved
        UserDefaults.standard.set([moved.x, moved.y], forKey: Self.placeKey)
    }
}

final class FirstClickHost: NSHostingView<VoiceModeView> {
    var resized: () -> Void = {}

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        DispatchQueue.main.async { [weak self] in self?.resized() }
    }
}

struct VoiceModeView: View {
    @ObservedObject var controller: VoiceModeController
    @State private var hovering = false

    private var mode: VoiceMode { controller.mode }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: controller.press) { mark }
                .accessibilityLabel(mode.phase == .listening ? tr("说完了", "Done talking") : tr("开始说话", "Start talking"))
            if let line {
                Text(line).lineLimit(1).truncationMode(.head).frame(maxWidth: 360).fixedSize(horizontal: line.count < 24, vertical: true)
            }
            buttons
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .onHover { hovering = $0 }
    }

    private var line: String? {
        switch mode.phase {
        case .ready: return nil
        case let .failed(message): return message
        case .listening where mode.text.isEmpty: return tr("正在听…", "Listening…")
        case .listening, .finishing, .placed, .kept: return mode.text.isEmpty ? nil : mode.text
        }
    }

    @ViewBuilder private var mark: some View {
        switch mode.phase {
        case .listening: Image(systemName: "stop.circle.fill").foregroundStyle(.red)
        case .finishing: ProgressView().controlSize(.small)
        case .placed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .ready, .kept, .failed: Image(systemName: "mic.circle.fill").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var buttons: some View {
        switch mode.phase {
        case .ready:
            if hovering { cross(tr("关闭语音模式", "Close Voice Mode")) { controller.setOpen(false) } }
        case .listening, .finishing:
            cross(tr("不要这段", "Discard this")) { controller.discard() }
        case .placed:
            Button(tr("复制", "Copy")) { controller.copy() }
        case .kept, .failed:
            if !mode.text.isEmpty {
                if mode.phase == .kept { Button(tr("放进输入框", "Put in Field")) { controller.putKept() } }
                Button(tr("复制", "Copy")) { controller.copy() }
                cross(tr("不要这段", "Discard this")) { controller.discard() }
            }
        }
    }

    private func cross(_ says: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "xmark").foregroundStyle(.secondary) }.accessibilityLabel(says).help(says)
    }
}
