import Foundation
import Testing

@Suite(.serialized)
struct SettingsFileMagicKeyAcceptanceTests {
    @Test func aChangedSettingsFileHasItsMagicKeyCheckedWhileSettingsAreOpen() throws {
        let report = try ControllerOffMainChild.run("round-settings")
        for name in ["viewIsUp", "nothingBefore"] {
            #expect(report[name] == "true", "the test missed its moment (\(name)): \(report)")
        }
        #expect(report["reloaded"] == "true", "the view didn't take the changed file: \(report)")
        #expect(report["checkedWithTheNewKey"] == "true", "the magic key of the changed file wasn't checked: \(report)")
        #expect(report["checkedWithoutAKey"] == "true", "the check still says what the older file had: \(report)")
    }

    static let harness = #"""

    @MainActor
    enum SettingsRound {
        static let chord = KeyShortcut(keyCode: 0x60, modifiers: .option, name: "⌥F5")

        static func run() {
            guard UserDefaults.standard.data(forKey: "magicChordTurnedOff") == nil else { exit(3) }
            Platform.current.secrets = .inMemory()
            SettingsModel.looksUpKeys = false
            DoctorSession.probe = { _ in Doctor.Facts() }
            let url = UpdateRound.home.appendingPathComponent("settings/config.json")
            var config = Config.default
            config.uiLanguage = "en"
            config.findRaycastScripts = false
            config.magicChord = nil
            write(config, to: url)
            let model = SettingsModel(configURL: url, persists: true)
            let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 880, height: 900), styleMask: [.titled],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.contentView = NSHostingView(rootView: SettingsView(model: model, page: .general))
            window.contentView?.layoutSubtreeIfNeeded()
            OffMain.pump(1.5)
            OffMain.say("viewIsUp", window.contentView?.subviews.isEmpty == false)
            OffMain.say("nothingBefore", MagicChordStatus.shared.check == nil && model.config.magicChord == nil)
            changes(config, model, url)
            window.contentView = nil
        }

        static func changes(_ config: Config, _ model: SettingsModel, _ url: URL) {
            var changed = config
            changed.magicChord = chord
            write(changed, to: url)
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            OffMain.say("reloaded", OffMain.pump(15) { model.config.magicChord == chord })
            OffMain.say("checkedWithTheNewKey", OffMain.pump(15) { MagicChordStatus.shared.check != nil })
            write(config, to: url)
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            OffMain.say("checkedWithoutAKey", OffMain.pump(15) { model.config.magicChord == nil && MagicChordStatus.shared.check == nil })
        }

        static func write(_ config: Config, to url: URL) {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try config.write(to: url)
            } catch { exit(3) }
        }
    }
    """#
}
