import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum PanelContrastShowcase {
    private struct Shot {
        var dark: Bool
        var scene: PanelContrastBackdrop.Scene
        var model: String

        var name: String { "\(dark ? "dark" : "light")-\(scene.rawValue)-\(model)" }
    }

    private static let minimum = 4.5

    static func run(output: URL) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        requireScreen()
        CandidateView.chatLook = ChatPanelLook()
        UIText.choice = "en"
        let backdrop = NSWindow(contentRect: PanelShowcase.backdrop, styleMask: [.borderless], backing: .buffered, defer: false)
        backdrop.level = .statusBar
        backdrop.orderFrontRegardless()
        var lines = ["appearance-window-panel,area,contrast"]
        for dark in [false, true] {
            for scene in PanelContrastBackdrop.Scene.allCases {
                backdrop.contentView = PanelContrastBackdrop(scene: scene)
                for (name, model) in PanelContrastModels.all {
                    lines += measured(Shot(dark: dark, scene: scene, model: name), model, over: backdrop, output: output)
                }
            }
        }
        report(lines, output: output)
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
        print(
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString), Increase Contrast "
                + "\(workspace.accessibilityDisplayShouldIncreaseContrast), Reduce Transparency "
                + "\(workspace.accessibilityDisplayShouldReduceTransparency), accent \(NSColor.controlAccentColor)")
    }

    private static func measured(_ shot: Shot, _ model: PanelModel, over backdrop: NSWindow, output: URL) -> [String] {
        let area = PanelShowcase.backdrop, panel = CandidatePanel.shared
        panel.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
        panel.show(model, anchor: NSRect(x: area.minX + 60, y: area.maxY - 40, width: 2, height: 20))
        hover(row: PanelContrastModels.hoveredRow, in: panel)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let url = output.appendingPathComponent(shot.name + ".png")
        if !screenshotAlone(url, above: backdrop) { print("contrast: another app's window is over \(shot.name)") }
        let areas = panel.view.contrastAreas, origin = NSPoint(x: panel.frame.minX - area.minX, y: area.maxY - panel.frame.maxY)
        panel.hide()
        // swiftlint:disable:next main_actor_blocking_call - the main thread of the contrast tool, which draws nothing meanwhile
        guard let data = try? Data(contentsOf: url), let image = NSBitmapImageRep(data: data)?.cgImage,
            let screen = NSScreen.screens.first?.colorSpace?.cgColorSpace, let pixels = PanelPixels(image, on: screen)
        else { return ["\(shot.name),no picture,0"] }
        let scale = CGFloat(image.width) / area.width
        return areas.compactMap { area in
            pixels.contrast(in: area.frame.offsetBy(dx: origin.x, dy: origin.y), scale: scale).map {
                "\(shot.name),\(area.name),\(String(format: "%.2f", $0))"
            }
        }
    }

    private static func hover(row: Int, in panel: CandidatePanel) {
        guard let frame = panel.view.rowFrame(row),
            let event = NSEvent.mouseEvent(
                with: .mouseMoved, location: panel.view.convert(NSPoint(x: frame.midX, y: frame.midY), to: nil),
                modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                eventNumber: 0, clickCount: 0, pressure: 0)
        else { return }
        panel.view.mouseMoved(with: event)
    }

    private static func screenshotAlone(_ url: URL, above backdrop: NSWindow) -> Bool {
        for _ in 0..<12 {
            if !isCovered(above: backdrop) {
                screenshot(url)
                if !isCovered(above: backdrop) { return true }
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        }
        return false
    }

    private static func isCovered(above backdrop: NSWindow) -> Bool {
        let height = NSScreen.screens.first?.frame.height ?? 0, area = PanelShowcase.backdrop
        let shown = CGRect(x: area.minX, y: height - area.maxY, width: area.width, height: area.height)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow], CGWindowID(backdrop.windowNumber)) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? Int32) != getpid(), (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return false }
            return frame.intersects(shown) && !frame.contains(shown)
        }
    }

    private static func screenshot(_ url: URL) {
        let area = PanelShowcase.backdrop, height = NSScreen.screens.first?.frame.height ?? area.maxY
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R", "\(Int(area.minX)),\(Int(height - area.maxY)),\(Int(area.width)),\(Int(area.height))", url.path]
        try? task.run()
        // swiftlint:disable:next blocking_call main_actor_blocking_call - the main thread of the contrast tool, which takes one picture at a time
        task.waitUntilExit()
    }

    private static func report(_ lines: [String], output: URL) {
        try? (lines.joined(separator: "\n") + "\n").write(
            to: output.appendingPathComponent("contrast.csv"), atomically: true, encoding: .utf8)
        var lowest: [String: Double] = [:]
        for line in lines.dropFirst() {
            let fields = line.split(separator: ",").map(String.init)
            guard fields.count == 3, let ratio = Double(fields[2]) else { continue }
            let key = fields[0].split(separator: "-").prefix(2).joined(separator: " ") + ": " + fields[1]
            lowest[key] = min(lowest[key] ?? ratio, ratio)
        }
        for (key, ratio) in lowest.sorted(by: { $0.key < $1.key }) {
            print(String(format: "%6.2f  ", ratio) + key + (ratio < minimum ? "  BELOW \(minimum)" : ""))
        }
    }
}

@MainActor
enum PanelContrastModels {
    static let hoveredRow = 7
    static var all: [(name: String, model: PanelModel)] { [("list", list), ("rows", rows), ("chat", chat)] }

    static var list: PanelModel {
        let texts = [
            "the original sentence", "first suggestion", "see you at 3 pm then", "third suggestion", "fourth suggestion",
            "fifth suggestion",
            "see you at 4 pm then", "hovered suggestion",
        ]
        var rows = texts.enumerated().map { index, text in
            PanelModel.Row(label: "\(index)", text: text, comment: "a short comment", kind: index == 0 ? .original : .candidate)
        }
        rows[1].action = "insert"
        rows[2].marks = PanelModel.RowMarks(changed: [0..<3], warned: [11..<15])
        for (index, tag) in [(3, "tag"), (4, "POLISH"), (5, "CONCISE"), (6, "FORMAL")] {
            rows[index].tag = PanelModel.Row.Tag(text: tag, tint: tag)
        }
        return PanelModel(
            rows: rows, highlighted: 1, header: ["Header line"], detail: "page 1",
            hints: [PanelModel.Hint("⏎", "insert"), PanelModel.Hint("esc", "close")], note: "A footer note")
    }

    static var rows: PanelModel {
        let pages = ["一以已意", "衣亿易依义", "异疑议医伊"].map { $0.map(String.init) }
        var model = PanelModel(rows: [], highlighted: 4, footer: "← → move · Esc less", detail: "page 2", horizontal: true)
        for (page, texts) in pages.enumerated() {
            let start = model.rows.count
            model.rows += texts.enumerated().map { index, text in
                PanelModel.Row(label: page == 1 ? "\(index + 1)" : "", text: text, comment: "［yi］", kind: .candidate)
            }
            model.lines.append(start..<model.rows.count)
        }
        model.line = 1
        return model
    }

    static var chat: PanelModel {
        let rows = [
            PanelModel.Row(
                label: "", text: "the first question", kind: .original, pickable: false,
                chatLine: .question(badge: "You", prefix: "", round: "Round 1")),
            PanelModel.Row(
                label: "", text: "the first answer", kind: .translation, pickable: false,
                chatLine: .answer(badge: "AI", prefix: "")),
            PanelModel.Row(
                label: "1", text: "a second version", comment: "a short comment", kind: .translation, choice: 0,
                chatLine: .version),
            PanelModel.Row(label: "2", text: "another version", kind: .translation, choice: 1, chatLine: .version),
        ]
        var model = PanelModel(rows: rows, highlighted: 3, hints: [PanelModel.Hint("⏎", "insert")])
        model.chat = PanelModel.Chat(title: "improve", current: 2, earlier: "↑ Round 1", inserts: 0)
        return model
    }
}
