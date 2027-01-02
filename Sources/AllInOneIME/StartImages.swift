import AllInOneIMECore
import AppKit

@MainActor
enum StartImages {
    static func run(output: URL, step: Int, chinese: Bool, dark: Bool) -> Never {
        guard (1...StartModel.stepCount).contains(step) else {
            printError("start=\(step): the start has steps 1 to \(StartModel.stepCount)")
            exit(2)
        }
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let suite = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-start-\(UUID().uuidString)")
        let model = StartModel(defaults: UserDefaults(suiteName: suite.path) ?? .standard, ourSourceID: InputSourceRegistrar.sourceID)
        model.start(currentSourceID: step == 1 ? nil : InputSourceRegistrar.sourceID)
        model.showSourceName("ABC")
        if step > 2 { model.permissionsDone() }
        if step > 3 { model.later() }
        StartPermissionsCard.shownStatuses = [.accessibility: .notDetermined, .notifications: .granted]
        if CommandLine.arguments.contains("--game") { model.game = StartGame.shown(level: step) }
        let settings = SettingsModel(configURL: Config.defaultURL, persists: false)
        let name = "start-\(step)" + (chinese ? "-zh" : "") + (dark ? "-dark" : "") + ".png"
        SettingsPageImages.render(StartView(model: model, settings: settings), size: NSSize(width: 560, height: 440),
                                  to: output.appendingPathComponent(name), appearance: dark ? .darkAqua : .aqua)
        exit(0)
    }
}
