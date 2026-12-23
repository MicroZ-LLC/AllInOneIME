import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
enum SettingsSidebarImages {
    static func run(output: URL, chinese: Bool, dark: Bool) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let samples = output.appendingPathComponent(".samples-sidebar-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
        let rig = SelfTest.AssistantRig(samples, name: "config.json", config: SelfTest.assistantSampleConfig)
        let assistant = SelfTest.sampleAssistant(rig, fine: false)
        assistant.dismissPreview()
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.profileShownAs = "default"
        model.config.extensionSources = ExtensionSourceSamples.sources
        ExtensionSourceController.shared.show(ExtensionSourceSamples.statuses())

        let name = "\(chinese ? "zh" : "en")-\(dark ? "dark" : "light")"
        for startsCompact in [false, true] {
            let sidebar = SettingsSidebarModel(defaults: nil, compact: startsCompact)
            let window = SettingsWindow.makeWindow(model, page: .common, assistant: assistant, sidebar: sidebar)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.alphaValue = 0
            window.setContentSize(NSSize(width: 880, height: 700))
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.orderFrontRegardless()
            wait(1)
            measure(window, "starts \(startsCompact ? "compact" : "full")")
            save(window, to: output.appendingPathComponent("sidebar-\(startsCompact ? "compact" : "full")-\(name).png"))
            for step in 1...4 {
                sidebar.toggle()
                wait(0.7)
                measure(window, "toggle \(step): \(sidebar.isFull ? "full" : "compact")")
            }
            window.close()
        }
        rig.restore()
        try? FileManager.default.removeItem(at: samples)
        exit(0)
    }

    private static func wait(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    private static func splitView(in view: NSView) -> NSSplitView? {
        (view as? NSSplitView) ?? view.subviews.lazy.compactMap(splitView).first
    }

    private static func measure(_ window: NSWindow, _ what: String) {
        let sidebar = window.contentView.flatMap(splitView)?.arrangedSubviews.first?.frame.width ?? 0
        print("  \(what): sidebar \(sidebar), window \(window.frame.width)×\(window.frame.height)")
    }

    private static func save(_ window: NSWindow, to url: URL) {
        guard let frame = window.contentView?.superview, let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { return }
        frame.cacheDisplay(in: frame.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("  \(url.path)")
    }
}
