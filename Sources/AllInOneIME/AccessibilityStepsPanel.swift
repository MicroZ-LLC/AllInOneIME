import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
enum AccessibilityStepsPanel {
    private static var panel: NSPanel?

    static func show() {
        guard let clicks = AccessibilityPane.clicks(), !AXIsProcessTrusted() else { return }
        close()
        let host = NSHostingController(rootView: AccessibilityStepsView(clicks: clicks, again: openAgain, allowed: close))
        let panel = NSPanel(contentViewController: host)
        panel.styleMask = [.titled, .closable, .nonactivatingPanel, .fullSizeContentView]
        panel.titlebarAppearsTransparent = true
        panel.title = AccessibilityPane.stepsTitle
        panel.titleVisibility = .hidden
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.setContentSize(host.view.fittingSize)
        if let room = NSScreen.main?.visibleFrame { panel.setFrameTopLeftPoint(NSPoint(x: room.minX + 10, y: room.maxY - 60)) }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private static func openAgain() { StartPermissionsCard.promptForAccessibility(afresh: true) }

    static func close() {
        panel?.close()
        panel = nil
    }
}

struct AccessibilityStepsView: View {
    static let width: CGFloat = 250

    let clicks: [String]
    let again: () -> Void
    let allowed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AccessibilityPane.stepsTitle).font(.headline)
            ForEach(clicks.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1)").fontWeight(.semibold).foregroundStyle(Color.accentColor).monospacedDigit()
                    Text(clicks[index]).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(tr("没看到？再打开一次", "Not listed? Open it again"), action: again).buttonStyle(.link)
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 16)
        .frame(width: Self.width, alignment: .topLeading)
        .task {
            while !Task.isCancelled, !AXIsProcessTrusted() {
                try? await Task.sleep(for: .seconds(StartPermissions.pollInterval))
            }
            if !Task.isCancelled { allowed() }
        }
    }
}
