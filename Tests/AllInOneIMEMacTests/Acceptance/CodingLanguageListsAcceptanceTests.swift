import Foundation
import Testing

@Suite(.serialized)
struct CodingLanguageListsAcceptanceTests {
    private static let report = Result { try ControllerOffMainChild.run("round-coding") }

    private static func list(_ key: String) throws -> [String] {
        try report.get()[key]?.components(separatedBy: "|") ?? []
    }

    @Test func theAddMenuOfSettingsHasAnInstalledLanguageThisVersionDoesNotName() throws {
        #expect(try Self.report.get()["namedByThisVersion"] == "false", "Rust is one of the built-in names now: take another language here")
        for time in ["before", "installed", "removed"] {
            let list = try Self.list("settings.\(time)")
            #expect(list.contains { $0.hasPrefix("Python") }, "the test did not find the languages in Add…, \(time): \(list)")
            #expect(list.filter { $0.lowercased().contains("rust") } == (time == "installed" ? ["Rust"] : []), "\(time): \(list)")
        }
    }

    @Test func theInputMenuHasAnInstalledLanguageThisVersionDoesNotName() throws {
        for time in ["before", "installed", "removed"] {
            let list = try Self.list("input.\(time)")
            #expect(list.contains { $0.hasPrefix("Python") }, "the test did not find the languages in the menu, \(time): \(list)")
            #expect(list.filter { $0.lowercased().contains("rust") } == (time == "installed" ? ["Rust"] : []), "\(time): \(list)")
        }
    }

    @Test func theInputMenuCallsTheChosenLanguageByItsName() throws {
        let report = try Self.report.get()
        #expect(report["chosen"] == "rust", "\(report)")
        #expect(report["chosen.item"] == "Code (Rust)", "\(report)")
        #expect(report["chosen.line"]?.contains("Code (Rust)") == true, "\(report)")
    }

    static let harness = #"""

    @MainActor
    enum CodingRound {
        static let rust = Data(#"{"language":"rust","title":"Rust","version":"1.0.0","keywords":["fn","let","match"],"builtins":["Vec"],"snippets":[{"trigger":"fn","body":"fn $0","title":"fn"}]}"#.utf8)

        static func run() {
            OffMain.say("namedByThisVersion", CodingLanguagePack.offered.contains { $0.language == "rust" })
            openSettings()
            threeTimes { OffMain.say("settings.\($0)", addMenu().joined(separator: "|")) }
            SettingsWindow.shared.window?.orderOut(nil)

            write(coding: "python")
            OffMain.make()
            OffMain.controller.services.loadSettings = { LiveConfig.current }
            threeTimes { OffMain.say("input.\($0)", (codeItem()?.submenu?.items ?? []).map(\.title).joined(separator: "|")) }
            choose()
        }

        static func openSettings() {
            Platform.current.secrets = .inMemory()
            SettingsModel.looksUpKeys = false
            DoctorSession.probe = { _ in Doctor.Facts() }
            write(coding: nil)
            _ = NSApp.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
            SettingsWindow.shared.show(page: .common, spot: .inputLanguages)
            SettingsWindow.shared.window?.alphaValue = 0
        }

        static func threeTimes(_ look: (String) -> Void) {
            look("before")
            install()
            look("installed")
            CodingPackManager.shared.remove("rust")
            look("removed")
        }

        static func choose() {
            install()
            let item = codeItem()?.submenu?.items.first { $0.representedObject as? String == "rust" }
            OffMain.controller.setCodingLanguage(item)
            OffMain.say("chosen", LiveConfig.current.codingLanguage ?? "none")
            OffMain.say("chosen.item", codeItem()?.title ?? "none")
            OffMain.say("chosen.line", inputs()?.title ?? "none")
        }

        static func install() {
            do { _ = try SuggestionsShared.packs.keep(rust, language: "rust") } catch { exit(3) }
            SuggestionsShared.packsChanged()
            CodingPackManager.shared.reload()
        }

        static func inputs() -> NSMenuItem? { OffMain.controller.menu().items.first { $0.tag == AllInOneIMEInputController.inputsTag } }

        static func codeItem() -> NSMenuItem? {
            inputs()?.submenu?.items.first { item in
                item.submenu?.items.contains { $0.action == #selector(AllInOneIMEInputController.setCodingLanguage(_:)) } == true
            }
        }

        static func addMenu() -> [String] {
            OffMain.pump(0.5)
            let deadline = Date().addingTimeInterval(15)
            var opens: Set<String> = []
            while Date() < deadline {
                for button in menuButtons() {
                    let titles = opened(button.press)
                    if titles.contains(where: { $0.hasPrefix("Python") }) { return titles }
                    opens.insert("\(button.name) opens \(titles)")
                }
                OffMain.pump(0.2)
            }
            let buttons = NSApp.windows.filter(\.isVisible).flatMap { nodes($0) }.filter(isButton).map { "\(role($0)) \(words($0))" }
            return ["no menu with languages; \(opens.sorted()); the buttons: \(buttons)"]
        }

        struct MenuButton {
            let name: String
            let press: () -> Void
        }

        static func menuButtons() -> [MenuButton] {
            let press = NSSelectorFromString("accessibilityPerformPress"), shown = NSApp.windows.filter(\.isVisible)
            let pullDowns = shown.flatMap { views($0.contentView) }.compactMap { $0 as? NSPopUpButton }.filter(\.pullsDown)
            let others = shown.flatMap { nodes($0) }.filter { node in
                role(node) == "AXMenuButton" && node.responds(to: press) && !pullDowns.contains { $0 === node || $0.cell === node }
            }
            return pullDowns.map { button in MenuButton(name: "NSPopUpButton \(words(button.cell ?? button))", press: { button.performClick(nil) }) }
                + others.map { node in MenuButton(name: "\(role(node)) \(words(node))", press: { _ = node.perform(press) }) }
        }

        final class Seen { var titles: [String]? }

        static func opened(_ press: () -> Void) -> [String] {
            let seen = Seen()
            let opens = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
                MainActor.assumeIsolated {
                    guard let menu = note.object as? NSMenu else { return }
                    let read = Timer(timeInterval: 0.2, repeats: false) { _ in
                        MainActor.assumeIsolated {
                            seen.titles = menu.items.map(\.title)
                            menu.cancelTracking()
                        }
                    }
                    RunLoop.main.add(read, forMode: .common)
                }
            }
            defer { NotificationCenter.default.removeObserver(opens) }
            press()
            OffMain.pump(1) { seen.titles != nil }
            OffMain.pump(0.1)
            return seen.titles ?? []
        }

        static func ax(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }

        static func role(_ node: NSObject) -> String { ax(node, "accessibilityRole") as? String ?? "?" }
        static func isButton(_ node: NSObject) -> Bool { role(node).hasSuffix("Button") }

        static func words(_ node: NSObject) -> [String] {
            ["accessibilityTitle", "accessibilityLabel", "accessibilityValue", "accessibilityHelp"].compactMap { key in
                let value = ax(node, key)
                return value as? String ?? (value as? NSAttributedString)?.string
            }.filter { !$0.isEmpty }
        }

        static func views(_ view: NSView?) -> [NSView] { view.map { [$0] + $0.subviews.flatMap { views($0) } } ?? [] }

        static func nodes(_ node: NSObject, depth: Int = 0) -> [NSObject] {
            guard depth < 60 else { return [] }
            return [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth: depth + 1) }
        }

        static func write(coding: String?) {
            var config = Config.default
            config.uiLanguage = "en"
            config.findRaycastScripts = false
            config.setOrder([Language.chinese, .english])
            config.codingLanguage = coding
            do {
                try FileManager.default.createDirectory(at: Config.defaultURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try config.write(to: Config.defaultURL)
            } catch { exit(3) }
        }
    }
    """#
}
