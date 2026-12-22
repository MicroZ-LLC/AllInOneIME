import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum PanelContrastShowcase {
    private static let probes = ["clear", "today", "new"]
    private static let scenes = ["white", "black", "code", "photo"]

    static func run(output: URL, options: [String]) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        if let probe = probes.first(where: { options.contains("probe=" + $0) }) {
            capture(probe: probe, output: output)
        } else {
            requireScreen()
            for probe in probes { child(probe: probe, output: output) }
            report(output: output)
        }
        exit(0)
    }

    private static func requireScreen() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = session?["CGSSessionScreenIsLocked"] as? Int == 1
        guard CGPreflightScreenCaptureAccess(), !locked else {
            print("contrast: needs an unlocked screen and Screen Recording permission")
            exit(1)
        }
        let workspace = NSWorkspace.shared
        print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString), Increase Contrast "
              + "\(workspace.accessibilityDisplayShouldIncreaseContrast), Reduce Transparency "
              + "\(workspace.accessibilityDisplayShouldReduceTransparency), accent \(NSColor.controlAccentColor), "
              + "color space \(NSScreen.main?.colorSpace?.localizedName ?? "unknown")")
    }

    private static func child(probe: String, output: URL) {
        let task = Process()
        task.executableURL = Bundle.main.executableURL
        task.arguments = ["--showcase", output.path, "contrast", "probe=" + probe]
        try? task.run()
        task.waitUntilExit()
    }

    private static func capture(probe: String, output: URL) {
        CandidateView.quietProbe = probe == "clear" ? .clear : probe == "today" ? .secondaryLabelColor : nil
        CandidateView.chatLook = ChatPanelLook()
        UIText.choice = "en"
        let backdrop = NSWindow(contentRect: PanelShowcase.backdrop, styleMask: [.borderless], backing: .buffered, defer: false)
        backdrop.orderFrontRegardless()
        let anchor = NSRect(x: PanelShowcase.backdrop.minX + 60, y: PanelShowcase.backdrop.maxY - 40, width: 2, height: 20)
        for dark in [false, true] {
            for scene in scenes {
                backdrop.contentView = PanelContrastBackdrop(scene: scene)
                for (name, model) in [("list", listModel), ("chat", chatModel)] {
                    CandidatePanel.shared.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    CandidatePanel.shared.show(model, anchor: anchor)
                    RunLoop.main.run(until: Date().addingTimeInterval(1))
                    screenshot(output.appendingPathComponent(file(probe, dark, scene, name)))
                    CandidatePanel.shared.hide()
                }
            }
        }
    }

    private static func file(_ probe: String, _ dark: Bool, _ scene: String, _ model: String) -> String {
        "\(probe)-\(dark ? "dark" : "light")-\(scene)-\(model).png"
    }

    private static func screenshot(_ url: URL) {
        let area = PanelShowcase.backdrop, height = NSScreen.screens.first?.frame.height ?? area.maxY
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R", "\(Int(area.minX)),\(Int(height - area.maxY)),\(Int(area.width)),\(Int(area.height))", url.path]
        try? task.run()
        task.waitUntilExit()
    }

    private static var listModel: PanelModel {
        var rows = ["first suggestion", "second suggestion", "third suggestion", "fourth suggestion", "fifth suggestion"]
            .enumerated().map { PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, comment: "a short comment", kind: .candidate) }
        rows[2].tag = PanelModel.Row.Tag(text: "tag")
        rows.insert(PanelModel.Row(label: "0", text: "the original sentence", comment: "original", kind: .original), at: 0)
        return PanelModel(rows: rows, highlighted: 1, header: ["Header line"], detail: "page 1",
                          hints: [PanelModel.Hint("⏎", "insert"), PanelModel.Hint("esc", "close")], note: "A footer note")
    }

    private static var chatModel: PanelModel {
        let rows = [
            PanelModel.Row(label: "", text: "the first question", kind: .original, pickable: false,
                           chatLine: .question(badge: "You", prefix: "", round: "Round 1")),
            PanelModel.Row(label: "", text: "the first answer", kind: .translation, pickable: false,
                           chatLine: .answer(badge: "AI", prefix: "")),
            PanelModel.Row(label: "1", text: "a second version", comment: "a short comment", kind: .translation, choice: 0,
                           chatLine: .version),
            PanelModel.Row(label: "2", text: "another version", kind: .translation, choice: 1, chatLine: .version),
        ]
        var model = PanelModel(rows: rows, highlighted: 3, hints: [PanelModel.Hint("⏎", "insert")])
        model.chat = PanelModel.Chat(title: "improve", current: 2, earlier: "↑ Round 1", inserts: 0)
        return model
    }

    private static func report(output: URL) {
        var lines = ["colour,appearance,scene,model,lowest,fifth percentile,darkest background,lightest background,pixels"]
        for probe in ["today", "new"] {
            for dark in [false, true] {
                for scene in scenes {
                    for model in ["list", "chat"] {
                        guard let shown = pixels(output.appendingPathComponent(file(probe, dark, scene, model))),
                              let behind = pixels(output.appendingPathComponent(file("clear", dark, scene, model))),
                              let line = measured(shown, behind, ink: ink(probe, dark: dark)) else { continue }
                        lines.append("\(probe),\(dark ? "dark" : "light"),\(scene),\(model),\(line)")
                    }
                }
            }
        }
        let table = lines.joined(separator: "\n") + "\n"
        try? table.write(to: output.appendingPathComponent("contrast.csv"), atomically: true, encoding: .utf8)
        print(table)
    }

    private static func ink(_ probe: String, dark: Bool) -> (MagicKeyPalette.RGB, Double) {
        var color = NSColor.gray
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            color = (probe == "today" ? NSColor.secondaryLabelColor : CandidateView.quietText).usingColorSpace(.sRGB) ?? .gray
        }
        return (rgb(color), Double(color.alphaComponent))
    }

    private static func rgb(_ color: NSColor) -> MagicKeyPalette.RGB {
        MagicKeyPalette.RGB(red: Double(color.redComponent), green: Double(color.greenComponent), blue: Double(color.blueComponent))
    }

    private static func pixels(_ url: URL) -> [MagicKeyPalette.RGB]? {
        guard let data = try? Data(contentsOf: url), let image = NSBitmapImageRep(data: data) else { return nil }
        return (0..<image.pixelsHigh).flatMap { y in
            (0..<image.pixelsWide).map { x in
                rgb(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .gray)
            }
        }
    }

    private static func measured(_ shown: [MagicKeyPalette.RGB], _ behind: [MagicKeyPalette.RGB],
                                 ink: (color: MagicKeyPalette.RGB, alpha: Double)) -> String? {
        let backgrounds = zip(shown, behind).filter { differs($0, $1) }.map(\.1)
        let ratios = backgrounds.map { background in
            let mix = { (top: Double, bottom: Double) in top * ink.alpha + bottom * (1 - ink.alpha) }
            let drawn = MagicKeyPalette.RGB(red: mix(ink.color.red, background.red), green: mix(ink.color.green, background.green),
                                            blue: mix(ink.color.blue, background.blue))
            return MagicKeyPalette.contrast(drawn, background)
        }.sorted()
        let grey = backgrounds.map { ($0.red + $0.green + $0.blue) / 3 }.sorted()
        guard let lowest = ratios.first, let darkest = grey.first, let lightest = grey.last else { return nil }
        return String(format: "%.2f,%.2f,%.3f,%.3f,%d", lowest, ratios[ratios.count / 20], darkest, lightest, ratios.count)
    }

    private static func differs(_ first: MagicKeyPalette.RGB, _ second: MagicKeyPalette.RGB) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) > 0.04
    }
}

private final class PanelContrastBackdrop: NSView {
    private let scene: String

    init(scene: String) {
        self.scene = scene
        super.init(frame: NSRect(origin: .zero, size: PanelShowcase.backdrop.size))
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        switch scene {
        case "white": NSColor.white.setFill()
        case "black": NSColor.black.setFill()
        case "code": NSColor(white: 0.12, alpha: 1).setFill()
        default: NSColor.gray.setFill()
        }
        bounds.fill()
        if scene == "code" { drawCode() }
        if scene == "photo" { drawPhoto() }
    }

    private func drawCode() {
        let colors: [NSColor] = [.systemPink, .systemGreen, .systemYellow, .systemTeal, .white]
        for line in 0..<30 {
            let code = "    let value\(line) = makeSomething(named: \"sample\", count: \(line * 7)) // \(line)"
            code.draw(at: NSPoint(x: 8, y: CGFloat(line) * 15),
                      withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                                       .foregroundColor: colors[line % colors.count]])
        }
    }

    private func drawPhoto() {
        NSGradient(colors: [.black, .systemBlue, .systemOrange, .white])?.draw(in: bounds, angle: 25)
        for index in 0..<4000 {
            let shade = CGFloat((index * 37) % 100) / 100
            NSColor(white: shade, alpha: 0.5).setFill()
            NSRect(x: CGFloat((index * 131) % Int(bounds.width)), y: CGFloat((index * 71) % Int(bounds.height)),
                   width: 6, height: 6).fill()
        }
    }
}
