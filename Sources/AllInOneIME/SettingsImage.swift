import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

enum SettingsImage {
    @MainActor
    static func render(_ model: SettingsModel, page: SettingsPage, inputTab: Input? = nil, keySheet: Provider? = nil,
                       assistant: AssistantModel? = nil, query: String = "", troubleshoot: Bool = false, learned: Bool = false,
                       to url: URL, appearance: NSAppearance.Name = .aqua, width: CGFloat = 880,
                       settle: (TimeInterval) -> Void) {
        let host = NSHostingView(rootView: SettingsView(model: model, page: page, inputTab: inputTab, keySheetShown: keySheet,
                                                        assistant: assistant, query: query, troubleshootShown: troubleshoot,
                                                        learnedShown: learned))
        let size = NSSize(width: width, height: 2600)
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.alphaValue = 0
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        settle(0.8)
        defer { window.close() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let cropped = trimmed(rep, sidebar: 300) else { return }
        try? cropped.representation(using: .png, properties: [:])?.write(to: url)
        print("  \(url.path) (\(Int(cropped.size.width))×\(Int(cropped.size.height)))")
    }

    private static func trimmed(_ rep: NSBitmapImageRep, sidebar: CGFloat) -> NSBitmapImageRep? {
        let scale = CGFloat(rep.pixelsWide) / rep.size.width
        let (w, h) = (rep.pixelsWide, rep.pixelsHigh)
        let x0 = Int(sidebar * scale)
        guard let background = rep.colorAt(x: w - 4, y: h - 4) else { return nil }
        func differs(_ c: NSColor?) -> Bool {
            guard let c = c?.usingColorSpace(.deviceRGB), let b = background.usingColorSpace(.deviceRGB) else { return false }
            return abs(c.redComponent - b.redComponent) + abs(c.greenComponent - b.greenComponent) + abs(c.blueComponent - b.blueComponent) > 0.03
        }
        var last = 0
        for y in stride(from: h - 1, through: 0, by: -1) {
            if autoreleasepool(invoking: { stride(from: x0, to: w - 30, by: 3).contains { differs(rep.colorAt(x: $0, y: y)) } }) { last = y; break }
        }
        let height = min(h, max(Int(560 * scale), last + Int(24 * scale)))
        guard let cg = rep.cgImage?.cropping(to: CGRect(x: 0, y: 0, width: w, height: height)) else { return nil }
        let out = NSBitmapImageRep(cgImage: cg)
        out.size = NSSize(width: rep.size.width, height: CGFloat(height) / scale)
        return out
    }
}
