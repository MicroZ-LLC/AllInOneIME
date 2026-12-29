import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsOffMainTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func openingSettingsOnEachPageChangesNoModelOrWindowOffTheMainThread() throws {
        let output = try Self.run("pages")
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.contains("ASKED /me"), "the account wasn't asked for (the stub saw no request): \(output)")
        #expect(lines.contains("ACCOUNT plus"), "the account's answer wasn't shown: \(output)")
        #expect(lines.contains("PROBED true"), "the Doctor's probes didn't run: \(output)")
        #expect(lines.contains("SHOWN true"), "the window didn't come up: \(output)")
        #expect(!lines.contains { $0.hasPrefix("OFFMAIN") }, "changed off the main thread:\n\(output)")
        #expect(!lines.contains { $0.hasPrefix("EXCEPTION") && $0.contains("onMain=false") }, "raised off the main thread:\n\(output)")
        #expect(lines.last == "DONE", "the child stopped (an isolation check?):\n\(output)")
    }

    @Test func aChangeMadeOffTheMainThreadIsTold() throws {
        let output = try Self.run("control")
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.contains { $0.hasPrefix("OFFMAIN SettingsModel.objectWillChange") }, "\(output)")
        #expect(!lines.contains { $0.hasPrefix("OFFMAIN NSWindow") }, "\(output)")
        #expect(lines.last == "DONE", "\(output)")
    }

    @Test func settingsReadsAgainOnlyAsItsOwnWindowBecomesKey() throws {
        let output = try Self.run("key")
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.contains("CONCERNS own=true sheet=true other=false nilKey=false nilSettings=false notAWindow=false"),
                "\(output)")
        #expect(lines.contains("READ other=false"), "read again as another window became key:\n\(output)")
        #expect(lines.contains("READ own=true"), "not read again as Settings became key:\n\(output)")
        #expect(lines.last == "DONE", "\(output)")
    }

    @Test func aPluginDeletedAndAJargonListMadeOutsideShowWhenSettingsComesBack() throws {
        let output = try Self.run("folders")
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.contains("PLUGIN installed=true"), "\(output)")
        #expect(lines.contains("PLUGIN deleted=true"), "a deleted plugin is still listed:\n\(output)")
        #expect(lines.contains("JARGON none=true"), "\(output)")
        #expect(lines.contains("JARGON row=true found=true"), "the row shows and the search doesn't find it:\n\(output)")
        #expect(lines.last == "DONE", "\(output)")
    }

    @Test func anUpdateKeepsAUsedAddonOnceAndNeverPutsARemovedOneBack() throws {
        let output = try Self.run("addons")
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.contains("ADDONS used first=true again=false"), "\(output)")
        #expect(lines.contains("ADDONS unused first=false again=false"), "\(output)")
        #expect(lines.contains("ADDONS unreadable first=error again=error"), "\(output)")
    }

    @Test func sumsAreLeftToMacOSInItsOwnTextFieldsOnly() throws {
        let output = try Self.run("sums")
        let lines = output.split(separator: "\n").map(String.init)
        for (app, system) in [("com.apple.TextEdit", true), ("com.google.Chrome", false), ("com.tencent.xinWeChat", false), ("none", false)] {
            #expect(lines.contains("SUMS \(app) system=\(system)"), "\(app):\n\(output)")
        }
    }

    @Test func eachModelAWindowObservesIsWatchedOffTheMainThread() throws {
        let output = try Self.run("watched")
        let lines = output.split(separator: "\n").map(String.init)
        for name in ["SettingsModel", "AWSProfileModel", "AssistantModel", "UpdateController", "LanguagePackManager",
                     "CodingPackManager", "ExtensionSourceController", "ICloudSyncController", "InputSourceStatus",
                     "FloatingPanel"] {
            #expect(lines.contains("WATCHED \(name) stack=true"), "\(name) isn't watched:\n\(output)")
        }
        #expect(lines.contains("VALUES false"), "a model's value is in the log:\n\(output)")
        #expect(lines.last == "DONE", "\(output)")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String) throws -> String {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("settings-off-main-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
            "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "2",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(120)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        return ((try? String(contentsOf: log, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct CompileFailure: Error, CustomStringConvertible { let description: String }

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("settings-off-main-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw CompileFailure(description: "main.swift: no `let arguments = …`") }
        let mainFile = scratch.appendingPathComponent("main.swift"), child = scratch.appendingPathComponent("SettingsOffMainChild.swift")
        try (String(main[..<cut.upperBound]) + "MainActor.assumeIsolated { SettingsOffMainChild.run(arguments.first ?? \"\") }\n")
            .write(to: mainFile, atomically: true, encoding: .utf8)
        try childSource.write(to: child, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let library = scratch.appendingPathComponent("PluginLibraryChild.swift")
        try PluginLibraryPageTests.childSource.write(to: library, atomically: true, encoding: .utf8)
        let signOut = scratch.appendingPathComponent("SignOutOfflineChild.swift")
        try (SignOutOfflineTests.childSource + CloudAutocompleteSignInHarness.standIns).write(to: signOut, atomically: true, encoding: .utf8)
        let executable = scratch.appendingPathComponent("settings-off-main")
        let swift = try SourceCompiler.compile(repository: repository,
                                               sources: ["-enable-actor-data-race-checks", mainFile.path, child.path, library.path, signOut.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw CompileFailure(description: errors.isEmpty ? swift.output : errors.joined(separator: "\n"))
        }
        return executable
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import Combine
        import ObjectiveC
        import OSLog
        import SwiftUI

        enum SettingsOffMainChild {
            static func say(_ line: String) { print(line); fflush(stdout) }

            /// Told once per kind: what changed off the main thread, with the thread's stack.
            static let told = NSLock()
            nonisolated(unsafe) static var kinds: Set<String> = []
            static func offMain(_ what: String) {
                guard !Thread.isMainThread else { return }
                guard told.withLock({ kinds.insert(what).inserted }) else { return }
                say("OFFMAIN \(what) thread=\(Thread.current.description)\n" + Thread.callStackSymbols.prefix(48).joined(separator: "\n"))
            }

            static func swizzle(_ original: Selector, _ replacement: Selector) {
                guard let a = class_getInstanceMethod(NSWindow.self, original),
                      let b = class_getInstanceMethod(NSWindow.self, replacement) else { return say("NOSWIZZLE \(original)") }
                method_exchangeImplementations(a, b)
            }

            nonisolated(unsafe) static var subscriptions: [AnyCancellable] = []
            static func watch<O: ObservableObject>(_ object: O, _ name: String) {
                subscriptions.append(object.objectWillChange.sink { _ in offMain(name + ".objectWillChange") })
            }

            static func pump(_ seconds: TimeInterval) {
                let end = Date().addingTimeInterval(seconds)
                while Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            }

            @MainActor static func run(_ way: String) {
                ExceptionLog.install { raised in say("EXCEPTION \(raised.name) thread=\(raised.thread) onMain=\(raised.onMain)") }
                NSApplication.shared.setActivationPolicy(.accessory)
                swizzle(#selector(NSWindow.setFrame(_:display:)), #selector(NSWindow.offMain_setFrame(_:display:)))
                swizzle(#selector(NSWindow.setFrame(_:display:animate:)), #selector(NSWindow.offMain_setFrame(_:display:animate:)))
                swizzle(#selector(NSWindow.setContentSize(_:)), #selector(NSWindow.offMain_setContentSize(_:)))
                URLProtocol.registerClass(StubService.self)
                let keychain = APIKeys.Keychain.inMemory()
                // A session token as the service gives one ("v1.<payload>.<mac>"), made up.
                _ = keychain.write(Provider.hosted.rawValue, "v1.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.EXAMPLE", "AllInOneIME Cloud",
                                   HostedService.host ?? "", nil, Date())
                APIKeys.keychain = keychain
                let model = SettingsWindow.shared.settings
                model.library = PluginLibraryChild.stubbed
                watch(model, "SettingsModel")
                watch(model.aws, "AWSProfileModel")
                watch(AssistantModel.shared, "AssistantModel")
                watch(UpdateController.shared, "UpdateController")
                watch(LanguagePackManager.shared, "LanguagePackManager")
                switch way {
                case "pages":
                    for page in SettingsPage.allCases {
                        SettingsWindow.shared.show(page: page)
                        pump(1.5)
                    }
                case "control":
                    SettingsWindow.shared.show(page: .ai)
                    pump(2)
                    DispatchQueue.global().async { model.objectWillChange.send() }
                case "key":
                    SettingsWindow.shared.show(page: .common)
                    pump(2)
                    becomingKey(model)
                case "library":
                    PluginLibraryChild.run(model)
                case "signOut":
                    SignOutOfflineChild.run(model)
                case "watched":
                    watched(model)
                case "folders":
                    SettingsWindow.shared.show(page: .commands)
                    pump(2)
                    filesChangedOutside(model)
                case "addons":
                    usedAddons()
                case "sums":
                    for app in ["com.apple.TextEdit", "com.google.Chrome", "com.tencent.xinWeChat"] {
                        say("SUMS \(app) system=\(SessionServices.mac.systemAnswersSums(app))")
                    }
                    say("SUMS none system=\(SessionServices.mac.systemAnswersSums(nil))")
                default:
                    say("FAIL unknown way \(way)")
                    _exit(2)
                }
                pump(3)
                say("PROBED \(AssistantModel.shared.probes > 0)")
                say("SHOWN \(SettingsWindow.shared.isVisible)")
                say("ACCOUNT \(model.account?.plan ?? "none")")
                say("DONE")
                _exit(0)
            }
        }

        extension SettingsOffMainChild {
            @MainActor static func usedAddons() {
                var used = CommandUsage()
                used.record("imessage")
                for (name, usage, text) in [("used", used, "{}"), ("unused", CommandUsage(), "{}"), ("unreadable", used, "{")] {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("addons-\(UUID().uuidString).json")
                    let suite = "addons-\(UUID().uuidString)"
                    guard let defaults = UserDefaults(suiteName: suite), (try? Data(text.utf8).write(to: url)) != nil else { return say("FAIL no store") }
                    func settle() { CommandNames.keepUsedAddons(configURL: url, defaults: defaults, usage: usage) }
                    func has() -> String { (try? Config.load(from: url)).map { String($0.addonCommands?.contains("imessage") == true) } ?? "error" }
                    settle()
                    let first = has()
                    if first == "true" {
                        let store = SettingsStore(configURL: url)
                        store.config.setAddon("imessage", installed: false)
                        store.save()
                    }
                    settle()
                    say("ADDONS \(name) first=\(first) again=\(has())")
                    defaults.removePersistentDomain(forName: suite)
                    try? FileManager.default.removeItem(at: url)
                }
            }

            /// `SettingsWindow.concerns`, then the config file changed by something else: another window becoming key
            /// reads nothing, Settings' own window becoming key reads it again.
            @MainActor static func becomingKey(_ model: SettingsModel) {
                guard let settings = SettingsWindow.shared.window else { return say("FAIL no window") }
                let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled],
                                     backing: .buffered, defer: true)
                let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled],
                                     backing: .buffered, defer: true)
                settings.beginSheet(sheet)
                pump(0.5)
                let concerns = { (key: Any?, window: NSWindow?) in SettingsWindow.concerns(keyWindow: key, settings: window) }
                say("CONCERNS own=\(concerns(settings, settings)) sheet=\(concerns(sheet, settings)) other=\(concerns(other, settings)) "
                    + "nilKey=\(concerns(nil, settings)) nilSettings=\(concerns(settings, nil)) notAWindow=\(concerns("settings", settings))")
                settings.endSheet(sheet)
                pump(1)
                var changed = model.config
                let before = changed.typeOutMistakes
                changed.typeOutMistakes.toggle()
                do { try changed.write() } catch { return say("FAIL write \(error)") }
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: other)
                pump(1.5)
                say("READ other=\(model.config.typeOutMistakes != before)")
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: settings)
                pump(1.5)
                say("READ own=\(model.config.typeOutMistakes != before)")
            }

            /// Each model a window observes sent off the main thread (none shown: nothing else sees it), then what the
            /// input method's log has of each.
            @MainActor static func watched(_ model: SettingsModel) {
                let started = Date()
                let marker = "made-up-request-\(UUID().uuidString)"
                AssistantModel.shared.request = marker
                let publishers: [(String, ObservableObjectPublisher)] = [
                    ("SettingsModel", model.objectWillChange), ("AWSProfileModel", model.aws.objectWillChange),
                    ("AssistantModel", AssistantModel.shared.objectWillChange),
                    ("UpdateController", UpdateController.shared.objectWillChange),
                    ("LanguagePackManager", LanguagePackManager.shared.objectWillChange),
                    ("CodingPackManager", CodingPackManager.shared.objectWillChange),
                    ("ExtensionSourceController", ExtensionSourceController.shared.objectWillChange),
                    ("ICloudSyncController", ICloudSyncController.shared.objectWillChange),
                    ("InputSourceStatus", InputSourceStatus.shared.objectWillChange),
                    ("FloatingPanel", FloatingPanel.shared.objectWillChange),
                ]
                let sent = DispatchSemaphore(value: 0)
                Thread {
                    for (_, publisher) in publishers { publisher.send(); publisher.send() }
                    sent.signal()
                }.start()
                while sent.wait(timeout: .now()) == .timedOut { pump(0.05) }
                pump(1)
                let messages: [String]
                do {
                    let store = try OSLogStore(scope: .currentProcessIdentifier)
                    messages = try store.getEntries(at: store.position(date: started))
                        .compactMap { $0 as? OSLogEntryLog }
                        .filter { $0.subsystem == "com.allinoneime.inputmethod.AllInOneIME" }
                        .map(\.composedMessage)
                } catch {
                    return say("FAIL log \(error)")
                }
                for (name, _) in publishers {
                    guard let index = messages.firstIndex(where: { $0.hasPrefix("objectWillChange of \(name) sent off the main thread") })
                    else { continue }
                    let told = messages[index...].prefix(3).joined(separator: "\n")
                    say("WATCHED \(name) stack=\(told.contains("__NSThread__start__") || told.contains("Combine"))")
                }
                say("VALUES \(messages.contains { $0.contains(marker) })")
            }
        }

        extension SettingsOffMainChild {
            @MainActor static func filesChangedOutside(_ model: SettingsModel) {
                let fm = FileManager.default, folder = PluginStore.directory.appendingPathComponent("tidy")
                let list = JargonLibrary.defaultURL
                func shown() -> Bool { model.plugins.contains { $0.name == "tidy" } }
                func comesBack() {
                    NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: SettingsWindow.shared.window)
                    pump(1.5)
                }
                func found() -> Bool { SettingsSpot.search("jargon", trigger: "@", config: model.config).contains(.jargonList) }
                do {
                    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                    try Data(#"{"name":"tidy","version":"1.0.0","api":1,"type":"prompt","prompt":"Tidy it."}"#.utf8)
                        .write(to: folder.appendingPathComponent("plugin.json"))
                    model.refreshPluginsInBackground()
                    pump(1.5)
                    say("PLUGIN installed=\(shown())")
                    try fm.removeItem(at: folder)
                    comesBack()
                    say("PLUGIN deleted=\(!shown())")
                    say("JARGON none=\(!found())")
                    try fm.createDirectory(at: list.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data("PRFAQ = a proposal\n".utf8).write(to: list)
                    comesBack()
                    say("JARGON row=\(model.jargonExists) found=\(found())")
                } catch {
                    say("FAIL \(error)")
                }
            }
        }

        extension NSWindow {
            @objc dynamic func offMain_setFrame(_ frame: NSRect, display: Bool) {
                SettingsOffMainChild.offMain("NSWindow.setFrame")
                offMain_setFrame(frame, display: display)
            }

            @objc dynamic func offMain_setFrame(_ frame: NSRect, display: Bool, animate: Bool) {
                SettingsOffMainChild.offMain("NSWindow.setFrame(animate)")
                offMain_setFrame(frame, display: display, animate: animate)
            }

            @objc dynamic func offMain_setContentSize(_ size: NSSize) {
                SettingsOffMainChild.offMain("NSWindow.setContentSize")
                offMain_setContentSize(size)
            }
        }

        /// Every request answered here, a moment later, on the loading thread: the account's (`/me`) as the service answers
        /// it, anything else with 404. Its path is told, nothing else.
        final class StubService: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                guard let url = request.url else { return }
                SettingsOffMainChild.say("ASKED \(url.path)")
                let me = url.path.hasSuffix("/me")
                let body = me ? #"{"email":"someone@example.com","freeLimit":20,"freeRemaining":19,"credits":0,"plan":"plus"}"# : "{}"
                let response = HTTPURLResponse(url: url, statusCode: me ? 200 : 404, httpVersion: "HTTP/1.1",
                                               headerFields: ["Content-Type": "application/json"])
                Thread.sleep(forTimeInterval: 0.05)
                if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
                client?.urlProtocol(self, didLoad: Data(body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }
        """#
}
