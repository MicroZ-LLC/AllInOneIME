enum SettingsSidebarGlassHarness {
    static let swift = #"""

final class SidebarBackdrop: NSView {
    var color = NSColor.black { didSet { needsDisplay = true } }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}

extension SidebarChild {
    static func behindWindow(_ root: NSView) -> [NSVisualEffectView] {
        subviews(root).compactMap { $0 as? NSVisualEffectView }.filter { $0.blendingMode == .behindWindow }
    }

    static func pixel(_ x: CGFloat, fromTheBottom y: CGFloat, of view: NSView) -> [Double]? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        let across = CGFloat(rep.pixelsWide) / view.bounds.width, down = CGFloat(rep.pixelsHigh) / view.bounds.height
        guard let color = rep.colorAt(x: Int(x * across), y: Int((view.bounds.height - y) * down))?.usingColorSpace(.sRGB) else { return nil }
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Double($0) }
    }

    static func steady(_ view: NSView) -> [[Double]]? {
        let deadline = Date().addingTimeInterval(10)
        var last: [[Double]]?
        while Date() < deadline {
            pump(0.3)
            let now = [CGFloat(60), 600].compactMap { pixel($0, fromTheBottom: 40, of: view) }
            if now.count == 2, now == last { return now }
            last = now
        }
        return last?.count == 2 ? last : nil
    }

    static func letsThrough(_ name: NSAppearance.Name, _ assistant: AssistantModel) -> String {
        let config = home.appendingPathComponent("glass-\(UUID().uuidString).json")
        try? Config.default.write(to: config)
        let host = NSHostingView(rootView: SettingsView(model: SettingsModel(configURL: config, persists: false), page: .common, assistant: assistant))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 880, height: 760), styleMask: [.titled, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: name)
        window.alphaValue = 0
        window.contentView = host
        window.setContentSize(NSSize(width: 880, height: 760))
        window.orderFrontRegardless()
        defer { window.close() }
        let deadline = Date().addingTimeInterval(15)
        repeat { pump(0.1) } while behindWindow(host).isEmpty && Date() < deadline
        pump(1.5)
        let backdrops = behindWindow(host).map { effect -> SidebarBackdrop in
            let backdrop = SidebarBackdrop(frame: effect.bounds)
            backdrop.autoresizingMask = [.width, .height]
            effect.addSubview(backdrop, positioned: .below, relativeTo: nil)
            return backdrop
        }
        guard !backdrops.isEmpty else { return "no view shows what is behind the window" }
        guard let black = steady(host) else { return "no picture of the window over black" }
        backdrops.forEach { $0.color = .white }
        guard let white = steady(host) else { return "no picture of the window over white" }
        return zip(white, black).map { over, under in String(format: "%.3f", zip(over, under).map { $0 - $1 }.min() ?? 0) }.joined(separator: " ")
    }

    static func glass(_ assistant: AssistantModel) {
        let workspace = NSWorkspace.shared
        emit("glass.solid", "\(workspace.accessibilityDisplayShouldReduceTransparency || workspace.accessibilityDisplayShouldIncreaseContrast)")
        emit("glass.light", letsThrough(.aqua, assistant))
        emit("glass.dark", letsThrough(.darkAqua, assistant))
    }
}

"""#
}
