import Foundation
import Testing

struct SettingsSidebarPillTests {
    private static let told: Result<[String: String], Error> = Result {
        let executable = try MagicKeyOnlyOneChild.compile(childSource, name: "settings-sidebar-pill")
        let result = try ReviewUI076Process.run(executable, [], repository: MagicKeyOnlyOneChild.repository, timeout: 120)
        guard result.status == 0 else {
            throw MagicKeyOnlyOneChild.Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))")
        }
        return ReviewUI076Process.values(result.output)
    }

    @Test(arguments: [("opened", "0"), ("picked", "2"), ("compact", "2"), ("pickedCompact", "1")])
    func thePillIsUnderTheChosenPageAndTheSystemHighlightIsOff(_ step: String, _ row: String) throws {
        let report = try Self.told.get()
        #expect(report["\(step).row"] == row, "\(report)")
        #expect(report["\(step).pill"] == report["\(step).rowRect"], "\(report)")
        #expect(report["\(step).highlight"] == "none", "\(report)")
    }

    @Test(arguments: [("key.before", "false"), ("key.first", "true"), ("key.resigned", "false"), ("key.again", "true")])
    func thePillStaysOnTheChosenRowWhenTheWindowBecomesKey(_ step: String, _ isKey: String) throws {
        let report = try Self.told.get()
        let places = ["key.before", "key.first", "key.resigned", "key.again"]
            .map { "\($0): row \(report["\($0).rowRect"] ?? "none"), pill \(report["\($0).pill"] ?? "none")" }.joined(separator: "\n")
        #expect(report["\(step).isKey"] == isKey, "\(places)")
        #expect(report["\(step).row"] == "1", "\(places)")
        #expect(report["\(step).rowRect"] != nil, "\(places)")
        #expect(report["\(step).pill"] == report["\(step).rowRect"], "\(places)")
        #expect(report["\(step).size"] == report["key.before.size"], "\(places)")
    }

    @Test(arguments: [("plain", "glass"), ("moreContrast", "solid"), ("lessTransparency", "solid")])
    func theGlassAndTheWhitePillGiveWayToSolidColorsWhenTheSystemAsks(_ setting: String, _ look: String) throws {
        let report = try Self.told.get()
        #expect(report["look.\(setting)"] == look, "\(report)")
        #expect(report["look.\(setting).fill"] == (look == "solid" ? "system" : "white"), "\(report)")
    }

    static let childSource = #"""

        Platform.current.secrets = .inMemory()
        MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

        @MainActor
        enum PillChild {
            static func emit(_ key: String, _ value: String) {
                print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString())
                fflush(stdout)
            }

            static func pump(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

            static func first<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
                (view as? V) ?? view.subviews.lazy.compactMap { first(type, in: $0) }.first
            }

            static func tell(_ step: String, _ table: NSTableView) {
                let pill = table.subviews.lazy.compactMap { $0 as? SettingsSidebarPillAnchor.PillView }.first
                emit("\(step).row", "\(table.selectedRow)")
                emit("\(step).pill", pill.map { "\($0.frame)" } ?? "no pill")
                emit("\(step).rowRect", "\(table.rect(ofRow: table.selectedRow).insetBy(dx: 10, dy: 1))")
                emit("\(step).highlight", table.selectionHighlightStyle == .none ? "none" : "system")
            }

            static func looks() {
                let settings: [(String, ColorSchemeContrast, Bool)] = [("plain", .standard, false), ("moreContrast", .increased, false),
                                                                       ("lessTransparency", .standard, true)]
                for (name, contrast, reduce) in settings {
                    let look = SettingsSidebarLook(contrast: contrast, reduceTransparency: reduce)
                    emit("look.\(name)", look == .solid ? "solid" : "glass")
                    emit("look.\(name).fill", look.pillFill == .selectedContentBackgroundColor ? "system" : "white")
                }
            }

            static func actAsTheActiveApp() {
                guard let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.isActive)) else { return }
                let active: @convention(block) (AnyObject) -> Bool = { _ in true }
                method_setImplementation(method, imp_implementationWithBlock(active))
            }

            static func tellKey(_ step: String, _ window: NSWindow, _ table: NSTableView) {
                pump(1)
                tell("key.\(step)", table)
                emit("key.\(step).isKey", "\(window.isKeyWindow)")
                emit("key.\(step).size", "\(window.frame.size)")
            }

            static func becomeKey() {
                actAsTheActiveApp()
                let config = FileManager.default.temporaryDirectory.appendingPathComponent("pill-key-\(UUID().uuidString).json")
                let window = SettingsWindow.makeWindow(SettingsModel(configURL: config, persists: false), page: .ai,
                                                       sidebar: SettingsSidebarModel(defaults: nil))
                window.alphaValue = 0
                window.setContentSize(NSSize(width: 880, height: 700))
                window.orderFrontRegardless()
                pump(1)
                guard let table = window.contentView.flatMap({ first(NSTableView.self, in: $0) }) else { return emit("key.missing", "no list") }
                tellKey("before", window, table)
                window.makeKey()
                tellKey("first", window, table)
                window.resignKey()
                tellKey("resigned", window, table)
                window.makeKey()
                tellKey("again", window, table)
                window.close()
            }

            static func run() {
                looks()
                let app = NSApplication.shared
                app.setActivationPolicy(.accessory)
                app.finishLaunching()
                let config = FileManager.default.temporaryDirectory.appendingPathComponent("pill-\(UUID().uuidString).json")
                let model = SettingsModel(configURL: config, persists: false)
                let sidebar = SettingsSidebarModel(defaults: nil)
                let window = SettingsWindow.makeWindow(model, page: .common, sidebar: sidebar)
                window.alphaValue = 0
                window.setContentSize(NSSize(width: 880, height: 700))
                window.orderFrontRegardless()
                pump(1)
                guard let table = window.contentView.flatMap({ first(NSTableView.self, in: $0) }) else { return emit("missing", "no list") }
                tell("opened", table)
                table.selectRowIndexes(IndexSet(integer: 2), byExtendingSelection: false)
                pump(0.7)
                tell("picked", table)
                sidebar.toggle()
                pump(0.7)
                tell("compact", table)
                table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
                pump(0.7)
                tell("pickedCompact", table)
                window.close()
                becomeKey()
            }
        }

        MainActor.assumeIsolated {
            PillChild.run()
            fflush(stdout)
            _exit(0)
        }
        """#
}
