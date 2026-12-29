import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
enum ScriptMakerImages {
    static func run(output: URL, chinese: Bool, dark: Bool) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let suffix = "-\(chinese ? "zh" : "en")-\(dark ? "dark" : "light")"
        snapshot(maker(.offline, asks: false), dark, output.appendingPathComponent("script-empty" + suffix + ".png"))
        for sample in Sample.allCases {
            snapshot(maker(sample, asks: true), dark, output.appendingPathComponent("script-\(sample.rawValue)" + suffix + ".png"))
        }
        exit(0)
    }

    enum Sample: String, CaseIterable { case working, offline, online, differs, failed, editing }

    static func maker(_ sample: Sample, asks: Bool) -> ScriptMakerModel {
        let maker = ScriptMaker(ask: { try await answer(sample, asked: $0.count) }, run: { _, input in result(sample, input) })
        let source = "function run(input, context) {\n  return input;\n}\n"
        let manifest = PluginManifest(name: "meet", version: "1.0.0", type: .script, summary: LocalizedText(en: "Meeting time", zh: "会议时间"), script: "main.js")
        let idea = UIText.chinese
            ? ScriptIdea(wish: "把口语时间写成正式的会议时间", typed: "周三下午3点", wanted: "2026-12-30（周三）15:00–16:00")
            : ScriptIdea(wish: "Turn a casual time into a proper meeting time", typed: "wed 3pm", wanted: "Wed, Dec 30, 15:00–16:00")
        let made = MadeScripts.Made(draft: ScriptDraft(manifest: manifest, source: source), idea: idea)
        let model = ScriptMakerModel(editing: sample == .editing ? made : nil, provider: .hosted, maker: maker, taken: []) { draft, _, _ in
            InstalledPlugin(manifest: draft.manifest, directory: PluginStore.directory, isLocal: true)
        }
        guard asks else { return model }
        (model.wish, model.typed, model.wanted) = (idea.wish, idea.typed, idea.wanted)
        if sample != .editing { model.ask() }
        return model
    }

    private nonisolated static func answer(_ sample: Sample, asked: Int) async throws -> String {
        if sample == .working { try await Task.sleep(for: .seconds(60)) }
        if sample == .failed { throw ScriptMaker.Failure.cannot("A script can't send email for you") }
        if asked > 1 { return #"{"keep": true}"# }
        let online = sample == .online
        return """
            {"name": "meet", "title": {"en": "Meeting time", "zh": "会议时间"}, "icon": "calendar", \
            "hosts": [\(online ? "\"api.example.com\"" : "")], "tries": ["fri 10am"]}
            ```js
            function run(input, context) { return \(online ? "fetch('https://api.example.com/').text" : "input"); }
            ```
            """
    }

    private nonisolated static func result(_ sample: Sample, _ input: String) -> String {
        if input == "fri 10am" { return "Fri, Jan 1, 10:00–11:00" }
        let end = sample == .differs ? "15:30" : "16:00"
        return input.hasPrefix("wed") ? "Wed, Dec 30, 15:00–\(end)" : "2026-12-30（周三）15:00–\(end)"
    }

    private static func snapshot(_ maker: ScriptMakerModel, _ dark: Bool, _ file: URL) {
        let view = ScriptMakerSheet(maker: maker, trigger: "@", byHand: {}, installed: { _ in })
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.controlActiveState, .key))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 480, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        window.setContentSize(host.fittingSize)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: file)
        print("  \(file.lastPathComponent) (\(Int(host.bounds.width))×\(Int(host.bounds.height)))")
        window.contentView = nil
        window.close()
    }
}
