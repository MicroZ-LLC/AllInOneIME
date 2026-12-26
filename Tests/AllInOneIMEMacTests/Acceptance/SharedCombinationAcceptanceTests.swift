import Foundation
import Testing

@Suite(.serialized)
struct SharedCombinationAcceptanceTests {
    private static let sharing = Result { try ControllerOffMainChild.run("tap-shared-sharing") }
    private static let dialog = Result { try ControllerOffMainChild.run("tap-shared-dialog") }
    private static let updates = Result { try ControllerOffMainChild.run("tap-shared-updates") }

    private func expectAll(_ report: [String: String], _ names: [String], _ comment: Comment,
                           sourceLocation: SourceLocation = #_sourceLocation) {
        for name in names + ["usersDefaultsUntouched"] {
            #expect(report[name] == "true", "\(name): \(comment) \(report)", sourceLocation: sourceLocation)
        }
    }

    @Test func onlyTheSameKeyWithTheSameModifierIsShared() throws {
        expectAll(try Self.sharing.get(),
                  ["nothingAtFirst", "same", "notAnotherModifier", "notAnotherKey", "notWithAnExtraModifier", "notWithoutAModifier"],
                  "shares answered for the wrong combination")
    }

    @Test func aNewerSharedCombinationReplacesTheOlderAndNoneClearsIt() throws {
        expectAll(try Self.sharing.get(), ["newerShared", "olderForgotten", "cleared"], "the remembered combination is wrong")
    }

    @Test func useAnywayOnAnUnknownAppsCombinationRemembersItAsShared() throws {
        expectAll(try Self.dialog.get(),
                  ["unknown.asked", "unknown.notBeforeUseAnyway", "unknown.saved", "unknown.shared", "unknown.onlyThatOne"],
                  "the combination of an app that can't be named isn't shared")
    }

    @Test func anUnknownAppBesideAnotherTakerIsRemembered() throws {
        expectAll(try Self.dialog.get(), ["unknownBesideNamed.shared", "unknownBesideMacOS.saved", "unknownBesideMacOS.shared"],
                  "an unknown app among the takers isn't remembered")
    }

    @Test func aFreeCombinationIsNotSharedAndClearsAnOlderOne() throws {
        expectAll(try Self.dialog.get(), ["free.seeded", "free.saved", "free.notShared", "free.olderCleared"], "a free combination is shared")
    }

    @Test func anAppKnownByNameIsNotSharedAndClearsAnOlderOne() throws {
        expectAll(try Self.dialog.get(), ["named.seeded", "named.saved", "named.notShared", "named.olderCleared"],
                  "a combination of an app known by name is shared")
    }

    @Test func anEarlierAttemptThatFoundAnUnknownAppDoesNotCount() throws {
        expectAll(try Self.dialog.get(),
                  ["thenFree.asked", "thenFree.saved", "thenFree.notShared", "thenNamed.asked", "thenNamed.saved", "thenNamed.notShared"],
                  "the unknown app of the attempt before is taken for this one's")
    }

    @Test func aChosenCharacterClearsAnOlderSharedCombination() throws {
        expectAll(try Self.dialog.get(), ["character.seeded", "character.saved", "character.olderCleared"],
                  "the older shared combination outlives the character")
    }

    @Test func aCharacterChosenAfterAnAttemptThatFoundAnUnknownAppLeavesNothingShared() throws {
        expectAll(try Self.dialog.get(), ["thenCharacter.asked", "thenCharacter.saved", "thenCharacter.notShared"],
                  "the attempt before the character is remembered as shared")
    }

    @Test func aSharedCombinationGoesToTheOtherAppOutsideTextFieldsOnly() throws {
        let report = try ControllerOffMainChild.run("tap-shared-routes")
        expectAll(report, ["list", "button", "desktop"], "the shared combination was kept outside a text field")
        expectAll(report, ["textField", "webArea", "focusUnread"], "the shared combination reached the other app where text may be typed")
    }

    @Test func aCombinationThatIsNotSharedStaysOursOutsideTextFields() throws {
        expectAll(try ControllerOffMainChild.run("tap-shared-not"), ["nothingShared", "otherModifier", "otherKey", "freeAfterShared"],
                  "a combination that isn't shared reached the app")
    }

    @Test func aMinimisedWindowWithATitleBarCountsLikeAnOpenOne() throws {
        expectAll(try Self.updates.get(), ["quietBefore", "listed", "openCounts", "minimisedCounts", "closedDoesNot", "minimisedWithoutTitleBarDoesNot"],
                  "the windows told to the automatic update are wrong")
    }

    @Test func anAutomaticUpdateWaitsUntilNoWindowIsMinimised() throws {
        expectAll(try Self.updates.get(), ["stagedWhileMinimised", "notInstalledWhileMinimised", "installedOnceClosed"],
                  "the update didn't follow the minimised window")
    }
}

enum SharedCombinationHarness {
    static func copySharing(_ source: URL, to directory: URL) throws -> String {
        let copy = directory.appendingPathComponent(source.lastPathComponent)
        try String(contentsOf: source, encoding: .utf8)
            .replacingOccurrences(of: "UserDefaults.standard", with: "SharedSuite.defaults")
            .replacingOccurrences(of: "UserDefaults = .standard", with: "UserDefaults = SharedSuite.defaults")
            .write(to: copy, atomically: true, encoding: .utf8)
        return copy.path
    }

    static let swift = #"""

    enum SharedSuite {
        static let name = "allinoneime-shared-combination-\(UUID().uuidString)"
        static let defaults: UserDefaults = {
            guard let defaults = UserDefaults(suiteName: name) else { exit(3) }
            return defaults
        }()
    }

    @MainActor
    enum SharedCombination {
        final class Takers: MagicChordTakers, @unchecked Sendable {
            private let lock = NSLock()
            private var answer: [MagicChordTaker] = []
            func set(_ takers: [MagicChordTaker]) { lock.withLock { answer = takers } }
            func takers(of chord: KeyShortcut) -> [MagicChordTaker] { lock.withLock { answer } }
        }

        final class StandInWindow: NSWindow {
            var (minimised, open) = (false, false)
            override var isMiniaturized: Bool { minimised }
            override var isVisible: Bool { open }
        }

        static let optionSpace = MagicChord.recommended
        static let optionF5 = KeyShortcut(keyCode: 0x60, modifiers: .option, name: "⌥F5")
        static let controlSpace = KeyShortcut(keyCode: 0x31, modifiers: .control, name: "⌃Space")
        static let unknown = MagicChordTaker(kind: .unknownApp, name: "")
        static let raycast = MagicChordTaker(kind: .app(bundleID: LauncherHotkeys.raycastID), name: "Raycast")
        static let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")
        static let suite = SharedSuite.defaults

        static func run(_ way: String) {
            UpdateController.shared.checksInBackground = false
            let before = usersOwn
            switch way {
            case "tap-shared-sharing": sharing()
            case "tap-shared-dialog": dialog()
            case "tap-shared-routes": routes()
            case "tap-shared-not": notShared()
            case "tap-shared-updates": updates()
            default: exit(3)
            }
            OffMain.say("usersDefaultsUntouched", usersOwn == before)
            suite.removePersistentDomain(forName: SharedSuite.name)
        }

        static var usersOwn: String? { UserDefaults.standard.string(forKey: MagicChordSharing.key) }

        static func shares(_ code: Int64, _ flags: CGEventFlags) -> Bool {
            MagicChordSharing.shares((keyCode: code, flags: flags.rawValue), in: suite)
        }

        static func isShared(_ chord: KeyShortcut) -> Bool {
            guard let flags = AllInOneIMEInputController.tapFlags(chord.modifiers) else { exit(3) }
            return MagicChordSharing.shares((AllInOneIMEInputController.tapKeyCode(chord), flags), in: suite)
        }

        static func seed(_ chord: KeyShortcut?) { MagicChordSharing.remember(chord, in: suite) }

        static func sharing() {
            OffMain.say("nothingAtFirst", !shares(49, .maskAlternate))
            seed(optionSpace)
            OffMain.say("same", shares(49, .maskAlternate))
            OffMain.say("notAnotherModifier", ![.maskControl, .maskCommand, .maskShift].contains { shares(49, $0) })
            OffMain.say("notAnotherKey", !shares(0x60, .maskAlternate) && !shares(4, .maskAlternate))
            OffMain.say("notWithAnExtraModifier", !shares(49, [.maskAlternate, .maskShift]))
            OffMain.say("notWithoutAModifier", !shares(49, []))
            seed(optionF5)
            OffMain.say("newerShared", shares(0x60, .maskAlternate))
            OffMain.say("olderForgotten", !shares(49, .maskAlternate))
            seed(nil)
            OffMain.say("cleared", !shares(0x60, .maskAlternate) && !shares(49, .maskAlternate))
        }

        @MainActor
        struct Rig {
            let takers = Takers()
            let model: SettingsModel
            let dialog: MagicKeyDialog

            init() {
                let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? "/nonexistent")
                let url = home.appendingPathComponent("config-\(UUID().uuidString).json")
                var config = Config.default
                config.uiLanguage = "en"
                config.commandTrigger = "~"
                config.magicChord = nil
                do { try config.write(to: url) } catch { exit(3) }
                model = SettingsModel(configURL: url, persists: true)
                dialog = MagicKeyDialog(settings: model, chordTakers: takers)
            }

            func attempt(_ found: [MagicChordTaker]) -> Bool {
                takers.set(found)
                dialog.recordRecommended()
                settle()
                if case .verdict = dialog.stage { return true }
                return false
            }

            func useAnyway(_ found: [MagicChordTaker]) -> Bool {
                let asked = attempt(found)
                dialog.useAnyway()
                settle()
                return asked && saved(optionSpace)
            }

            func choose(_ character: String) {
                dialog.startRecording()
                press(0x14, character, .shift) { dialog.stage != .recording }
            }

            func saved(_ chord: KeyShortcut?) -> Bool { model.config.magicChord == chord && dialog.finished }
            func savedCharacter(_ character: String) -> Bool { model.config.commandTrigger == character && saved(nil) }
        }

        static func settle() {
            for _ in 0..<2 {
                MagicChordStatus.queue.sync {}
                OffMain.pump(0.05)
            }
        }

        static func press(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags, until taken: () -> Bool) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: characters,
                                               isARepeat: false, keyCode: code) else { exit(3) }
            NSApp.postEvent(event, atStart: false)
            let deadline = Date().addingTimeInterval(15)
            while !taken(), Date() < deadline {
                guard let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) else { continue }
                NSApp.sendEvent(next)
            }
            settle()
        }

        static func prepareDialogs() {
            Platform.current.secrets = .inMemory()
            SettingsModel.looksUpKeys = false
            MagicChordStatus.shared.frozen = true
        }

        static func dialog() {
            prepareDialogs()
            NSApp.setActivationPolicy(.accessory)
            NSApp.finishLaunching()
            unknownApps()
            for (name, found) in [("free", [MagicChordTaker]()), ("named", [raycast])] {
                seed(optionF5)
                let rig = Rig()
                OffMain.say("\(name).seeded", isShared(optionF5))
                save(found, in: rig, as: name)
                OffMain.say("\(name).olderCleared", !isShared(optionF5))
            }
            for (name, found) in [("thenFree", [MagicChordTaker]()), ("thenNamed", [raycast])] {
                seed(nil)
                let rig = Rig()
                OffMain.say("\(name).asked", rig.attempt([unknown]))
                save(found, in: rig, as: name)
            }
            characters()
        }

        static func save(_ found: [MagicChordTaker], in rig: Rig, as name: String) {
            if found.isEmpty {
                let asked = rig.attempt(found)
                OffMain.say("\(name).saved", !asked && rig.saved(optionSpace))
            } else {
                OffMain.say("\(name).saved", rig.useAnyway(found))
            }
            OffMain.say("\(name).notShared", !isShared(optionSpace))
        }

        static func unknownApps() {
            seed(nil)
            let alone = Rig()
            OffMain.say("unknown.asked", alone.attempt([unknown]))
            OffMain.say("unknown.notBeforeUseAnyway", !isShared(optionSpace))
            alone.dialog.useAnyway()
            settle()
            OffMain.say("unknown.saved", alone.saved(optionSpace))
            OffMain.say("unknown.shared", isShared(optionSpace))
            OffMain.say("unknown.onlyThatOne", !isShared(controlSpace) && !isShared(optionF5))

            seed(nil)
            let named = Rig().useAnyway([raycast, unknown])
            OffMain.say("unknownBesideNamed.shared", named && isShared(optionSpace))

            seed(nil)
            let system = Rig()
            _ = system.attempt([spotlight, unknown])
            system.takers.set([unknown])
            system.dialog.turnOff(MagicKeyConfirmation(chord: optionSpace, ids: [], names: []))
            settle()
            OffMain.say("unknownBesideMacOS.saved", system.saved(optionSpace))
            OffMain.say("unknownBesideMacOS.shared", isShared(optionSpace))
        }

        static func characters() {
            seed(optionF5)
            let older = Rig()
            OffMain.say("character.seeded", isShared(optionF5))
            older.choose("#")
            OffMain.say("character.saved", older.savedCharacter("#"))
            OffMain.say("character.olderCleared", !isShared(optionF5))

            seed(nil)
            let rig = Rig()
            OffMain.say("thenCharacter.asked", rig.attempt([unknown]))
            rig.choose("#")
            OffMain.say("thenCharacter.saved", rig.savedCharacter("#"))
            OffMain.say("thenCharacter.notShared", !isShared(optionSpace))
        }

        static func prepareRoutes() {
            prepareDialogs()
            KeyGuard.shared.installTestPort()
            TakeoverTap.standInClient()
            OutsideTap.field.app = "com.apple.finder"
            OffMain.controller.passwordField = { false }
            OutsideTap.configure(TakeoverTap.config)
            OutsideTap.launcher([])
        }

        static func routes() {
            prepareRoutes()
            guard Rig().useAnyway([unknown]) else { exit(3) }
            for (name, tree) in [("list", OutsideTap.list), ("button", OutsideTap.focused("AXButton")),
                                 ("desktop", OutsideTap.desktop(icons: true))] {
                OutsideTap.activate(tree)
                OffMain.say(name, OutsideTap.passesNow())
            }
            OutsideTap.keep("textField", OutsideTap.text)
            OutsideTap.keep("webArea", OutsideTap.focused("AXWebArea"))
            OutsideTap.keep("focusUnread", OutsideTap.window(OutsideTap.node("AXList")), focusError: .cannotComplete)
        }

        static func notShared() {
            prepareRoutes()
            seed(nil)
            OutsideTap.keep("nothingShared", OutsideTap.list)
            seed(controlSpace)
            OutsideTap.keep("otherModifier", OutsideTap.list)
            seed(optionF5)
            OutsideTap.keep("otherKey", OutsideTap.list)
            guard Rig().useAnyway([unknown]) else { exit(3) }
            _ = Rig().attempt([])
            OutsideTap.keep("freeAfterShared", OutsideTap.list)
        }

        static func window(_ style: NSWindow.StyleMask) -> StandInWindow {
            let window = StandInWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: style, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            return window
        }

        static var windowCounts: Bool { UpdateController.shared.automatic.quiet()?.panelOpen == true }

        static func updates() {
            OffMain.say("quietBefore", !windowCounts)
            let titled = window([.titled, .miniaturizable]), plain = window([.borderless])
            OffMain.say("listed", NSApp.windows.contains(titled) && NSApp.windows.contains(plain))
            titled.open = true
            OffMain.say("openCounts", windowCounts)
            (titled.open, titled.minimised) = (false, true)
            OffMain.say("minimisedCounts", windowCounts)
            install(titled)
            OffMain.say("closedDoesNot", !windowCounts)
            plain.minimised = true
            OffMain.say("minimisedWithoutTitleBarDoesNot", !windowCounts)
        }

        static func install(_ window: StandInWindow) {
            var staged = 0, installed = 0
            let updater = AutomaticUpdater<String>(defaults: suite) { _ in
                staged += 1
                return "staged"
            }
            var config = Config.default
            (config.checkForUpdates, config.installsUpdates) = (true, true)
            let offered = manifest()
            updater.config = { config }
            updater.inPlace = { true }
            updater.offer = { offered }
            updater.uptime = { ProcessInfo.processInfo.systemUptime + 100_000 }
            updater.quiet = { UpdateController.shared.automatic.quiet() }
            updater.install = { _, _ in installed += 1 }
            suite.set(Date().addingTimeInterval(-3 * 24 * 3600), forKey: AutomaticUpdateKeys.told)
            step(updater)
            OffMain.say("stagedWhileMinimised", staged == 1)
            OffMain.say("notInstalledWhileMinimised", installed == 0)
            window.minimised = false
            step(updater)
            OffMain.say("installedOnceClosed", installed == 1)
        }

        static func step(_ updater: AutomaticUpdater<String>) {
            var done = false
            Task { @MainActor in
                await updater.step()
                done = true
            }
            guard OffMain.pump(10, until: { done }) else { exit(3) }
        }

        static func manifest() -> UpdateManifest {
            let fields: [String: Any] = [
                "schema": 1, "version": "99.0.0", "build": "1", "minimumSystemVersion": "14.0",
                "url": "https://github.com/MicroZ-LLC/AllInOneIME/releases/download/v99.0.0/AllInOneIME-99.0.0-update.zip",
                "sha256": String(repeating: "a", count: 64), "size": 1000,
                "notesURL": "https://github.com/MicroZ-LLC/AllInOneIME/releases/tag/v99.0.0", "summary": ["en": "One.", "zh": "一。"]]
            guard let data = try? JSONSerialization.data(withJSONObject: fields),
                  let made = try? JSONDecoder().decode(UpdateManifest.self, from: data) else { exit(3) }
            return made
        }
    }
    """#
}
