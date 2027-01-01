import AllInOneIMECore
import Foundation

enum StartTryFieldReviewChild {
    private static let translations: String = {
        let folder = TestScratch.temporary("start-translations-\(UUID().uuidString)", isDirectory: true)
        for catalog in [CoreCheckout.catalog, Review076P2Child.repository.appendingPathComponent("Resources/Localizable.xcstrings")] {
            guard let data = try? Data(contentsOf: catalog), let tables = try? StringCatalog.tables(from: data) else { continue }
            for (language, entries) in tables { write(entries, language: language, in: folder) }
        }
        return folder.path
    }()

    private static func write(_ entries: [String: String], language: String, in folder: URL) {
        let file = folder.appendingPathComponent("\(language).lproj/Localizable.strings")
        let before = (NSDictionary(contentsOf: file) as? [String: String]) ?? [:]
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        (before.merging(entries) { $1 } as NSDictionary).write(to: file, atomically: true)
    }

    static let ways = #"""

    import SwiftUI

    extension P2 {
        static func tryInputs() {
            func say(_ name: String, example: String?, step: Int = 4, key: Bool, typed: Bool = false, trusted: Bool) {
                let input = StartModel.tryInput(example: example, step: step, windowIsKey: key, typed: typed, trusted: trusted)
                P2.say(name, input.map { $0 == .keys ? "keys" : "text" } ?? "none")
            }
            say("triggerKey", example: nil, key: true, trusted: true)
            say("triggerNotKey", example: nil, key: false, trusted: true)
            say("triggerTyped", example: nil, key: true, typed: true, trusted: true)
            say("triggerStepTwo", example: nil, step: 2, key: true, trusted: true)
            say("triggerStepThree", example: nil, step: 3, key: true, trusted: true)
            say("exampleKey", example: "safari", key: true, trusted: true)
            say("exampleTyped", example: "safari", key: true, typed: true, trusted: true)
            say("untrustedTriggerKey", example: nil, key: true, trusted: false)
            say("untrustedTriggerNotKey", example: nil, key: false, trusted: false)
            say("untrustedTriggerTyped", example: nil, key: true, typed: true, trusted: false)
            say("untrustedTriggerStepTwo", example: nil, step: 2, key: false, trusted: false)
            say("untrustedTriggerStepThree", example: nil, step: 3, key: false, trusted: false)
            say("untrustedExample", example: "200*15%", key: true, typed: true, trusted: false)
        }

        static func windowBecameKey() {
            let defaults = UserDefaults(suiteName: home.appendingPathComponent("start-defaults").path) ?? .standard
            let ours = InputSourceRegistrar.sourceID
            let model = StartModel(defaults: defaults, ourSourceID: ours)
            model.start(currentSourceID: ours)
            say("allowedAtFirst", model.keysAllowed)
            model.windowBecameKey(trusted: true)
            say("asksAtTwo", model.triggerAsks)
            model.permissionsDone()
            model.windowBecameKey(trusted: true)
            say("asksAtThree", model.triggerAsks)
            model.later()
            say("step", model.step)
            model.windowBecameKey(trusted: true)
            say("asksAtFour", model.triggerAsks)
            model.windowBecameKey(trusted: false)
            say("asksAgain", model.triggerAsks)
            say("allowedWithout", model.keysAllowed)
            model.triggerWasTyped()
            model.windowBecameKey(trusted: true)
            say("asksAfterTyped", model.triggerAsks)
            say("allowedWith", model.keysAllowed)
        }

        static func chineseQuestion() {
            func ways(_ setup: ChineseSetup, _ languages: [String]) -> String {
                let asked = ChineseStart.question(setup, systemLanguages: languages)
                return asked.map { $0.map { "\($0.scheme.rawValue)/\($0.characters.rawValue)" }.joined(separator: " ") } ?? "none"
            }
            let pinyin = ChineseTyping(scheme: .full, characters: .simplified)
            say("knownWay", ways(.chosen(pinyin), ["zh-Hans-CN"]))
            say("offered", ways(.ask([pinyin]), ["zh-Hant-HK"]))
            say("english", ways(.none, ["en-US"]))
            say("englishThenHongKong", ways(.none, ["en-HK", "zh-Hant-HK"]))
        }

        static func sourceAdded() {
            let defaults = UserDefaults(suiteName: home.appendingPathComponent("start-defaults").path) ?? .standard
            let model = StartModel(defaults: defaults, ourSourceID: InputSourceRegistrar.sourceID)
            var switches = 0
            func changed(_ added: Bool) { model.inputSourcesChanged(added: added) { switches += 1 } }
            model.start(currentSourceID: "com.apple.keylayout.ABC")
            model.inputSourceAdded(true)
            changed(true)
            say("addedBefore", switches)
            model.inputSourceAdded(false)
            changed(false)
            say("anotherAdded", switches)
            changed(true)
            say("oursAdded", switches)
            changed(true)
            say("toldTwice", switches)
            model.inputSourceChanged(to: InputSourceRegistrar.sourceID)
            changed(false)
            changed(true)
            say("pastStepOne", switches)
        }

        static func startFits() {
            UIText.app = Bundle(path: "\#(translations)") ?? .main
            StartPermissionsCard.shownStatuses = [.accessibility: .notDetermined, .notifications: .notDetermined]
            say("languages", UIText.shipped.joined(separator: " "))
            say("room", Int(StartView.windowSize(itemByItem: true).height))
            for language in UIText.shipped {
                UIText.choice = InterfaceLanguage.setting(for: language)
                let card = AccessibilityStepsView(clicks: AccessibilityPane.clicks(itemByItem: true) ?? [], again: {}, allowed: {})
                say("\(language).card", Int(NSHostingView(rootView: card).fittingSize.height))
                say(language, (1...StartModel.stepCount).map { String(startHeight($0)) }.joined(separator: " "))
            }
        }

        static func settingsSheet() {
            func listed(_ windows: [(pid_t, Int)]) -> [SystemSettings.Window] {
                windows.enumerated().map { SystemSettings.Window(owner: $1.0, layer: $1.1, number: $0) }
            }
            func sheet(_ windows: [(pid_t, Int)]) -> Bool { SystemSettings.hasSheet(listed(windows), of: 700) }
            func covered(_ windows: [(pid_t, Int)]) -> Bool { SystemSettings.covers(2, in: listed(windows), of: 700) }
            say("listOpen", sheet([(700, 0), (700, 0), (81, 25), (502, 0)]))
            say("listOpenOn15", sheet([(502, 0), (700, 0), (81, 25), (700, 0)]))
            say("startBehind", covered([(81, 25), (700, 0), (900, 0)]))
            say("startInFront", covered([(81, 25), (502, 0), (900, 0), (700, 0)]))
            say("listClosed", sheet([(700, 0), (81, 25), (502, 0), (502, 0)]))
        }

        static func afterPassword() {
            let us = "com.apple.keylayout.US"
            say("leftOnUS", InputSourceAfterPassword.isTaken(passwordAsked: false, current: us, ours: "ours"))
            say("passwordAsked", InputSourceAfterPassword.isTaken(passwordAsked: true, current: us, ours: "ours"))
            say("ours", InputSourceAfterPassword.isTaken(passwordAsked: false, current: "ours", ours: "ours"))
        }

        static func startHeight(_ step: Int) -> Int {
            let defaults = UserDefaults(suiteName: home.appendingPathComponent("start-\(UUID().uuidString)").path) ?? .standard
            let model = StartModel(defaults: defaults, ourSourceID: "ours")
            model.start(currentSourceID: step == 1 ? nil : "ours")
            if step > 2 { model.permissionsDone() }
            if step > 3 { model.later() }
            model.windowBecameKey(trusted: false)
            let settings = SettingsModel(configURL: home.appendingPathComponent("start.json"), persists: false)
            let host = NSHostingView(rootView: StartView(model: model, settings: settings, itemByItem: true, height: nil))
            host.layoutSubtreeIfNeeded()
            return Int(host.fittingSize.height.rounded(.up))
        }

        static func startTryField(_ way: String) -> Bool {
            switch way {
            case "start-try-input": tryInputs()
            case "start-became-key": windowBecameKey()
            case "start-source-added": sourceAdded()
            case "start-chinese-question": chineseQuestion()
            case "start-settings-sheet": settingsSheet()
            case "start-after-password": afterPassword()
            case "start-fits": startFits()
            default: return false
            }
            return true
        }
    }
    """#
}
