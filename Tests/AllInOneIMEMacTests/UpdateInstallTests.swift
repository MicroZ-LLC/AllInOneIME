import AllInOneIMETestSupport
import Foundation
import Security
import Testing
@testable import AllInOneIMECore

struct UpdateInstallTests {
    static func manifest(version: String, build: String) throws -> UpdateManifest {
        let fields: [String: Any] = [
            "schema": 1, "version": version, "build": build, "minimumSystemVersion": "14.0",
            "url": "https://github.com/MicroZ-LLC/AllInOneIME/releases/download/v0.7.0/AllInOneIME-0.7.0-update.zip",
            "sha256": String(repeating: "a", count: 64), "size": 1000,
            "notesURL": "https://github.com/MicroZ-LLC/AllInOneIME/releases/tag/v\(version)",
            "summary": ["en": "One-click updates.", "zh": "一键更新。"]]
        return try JSONDecoder().decode(UpdateManifest.self, from: JSONSerialization.data(withJSONObject: fields))
    }

    @Test func theManifestIsTheSitesOwn() {
        #expect(Updater.defaultManifestURL.absoluteString == "https://allinoneime.com/update-v2.json")
    }

    @Test func onlyTheManifestsAppsAreUnpackedAndAccepted() throws {
        let work = TestScratch.temporary("update-unpack-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let manifest = try Self.manifest(version: "0.7.0", build: "9")
        func attempt(_ name: String, version: String = "0.7.0", build: String = "9", imeID: String = Updater.bundleID,
                     settingsID: String = Updater.settingsBundleID, sign: Bool = true, settings: Bool = true,
                     team: String? = nil) throws -> UpdatePayload {
            let source = work.appendingPathComponent("\(name)-src", isDirectory: true)
            try FakeApp.make(source.appendingPathComponent(Updater.inputMethodName), id: imeID, version: version, build: build, sign: sign)
            if settings {
                try FakeApp.make(source.appendingPathComponent(Updater.settingsAppName), id: settingsID, version: version,
                                 build: build, sign: sign)
            }
            let zip = work.appendingPathComponent("\(name).zip")
            try FakeApp.run("/usr/bin/ditto", ["-c", "-k", source.path, zip.path])
            let into = work.appendingPathComponent("\(name)-out", isDirectory: true)
            try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
            return try Updater.unpack(zip, into: into, manifest: manifest, team: team)
        }
        let payload = try attempt("good")
        #expect(payload.inputMethod.lastPathComponent == "AllInOneIME.app" && FileManager.default.fileExists(atPath: payload.settingsApp.path))
        #expect(throws: UpdateError.invalidApp("AllInOneIME.app is version 0.6.9, not 0.7.0")) { try attempt("old", version: "0.6.9") }
        #expect(throws: UpdateError.invalidApp("AllInOneIME.app is build 8, not 9")) { try attempt("build", build: "8") }
        #expect(throws: UpdateError.invalidApp("AllInOneIME.app's bundle ID")) { try attempt("id", imeID: "com.example.other") }
        #expect(throws: UpdateError.invalidApp("AllInOneIME Settings.app's bundle ID")) {
            try attempt("settings id", settingsID: "com.example.settings")
        }
        #expect(throws: UpdateError.invalidApp("AllInOneIME Settings.app is missing")) { try attempt("half", settings: false) }
        #expect(throws: (any Error).self) { try attempt("unsigned", sign: false) }
        #expect(throws: UpdateError.invalidApp("AllInOneIME.app's code signature (\(errSecCSReqFailed))")) {
            try attempt("other team", team: "9SR8N3UD5Y")
        }
        let bad = work.appendingPathComponent("not-a.zip")
        try Data("not a zip".utf8).write(to: bad)
        #expect(throws: (any Error).self) { try Updater.unpack(bad, into: work, manifest: manifest) }
    }

    @Test func aPackedArchiveIsUnpackedAndCheckedLikeTheZip() throws {
        let work = TestScratch.temporary("update-packed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let source = work.appendingPathComponent("src", isDirectory: true)
        try FakeApp.make(source.appendingPathComponent(Updater.inputMethodName), id: Updater.bundleID, version: "0.7.0", build: "9", sign: true)
        try FakeApp.make(source.appendingPathComponent(Updater.settingsAppName), id: Updater.settingsBundleID, version: "0.7.0",
                         build: "9", sign: true)
        let archive = work.appendingPathComponent("update.zip")
        try FakeApp.run("/usr/bin/tar", ["-cJf", archive.path, "-C", source.path, Updater.inputMethodName, Updater.settingsAppName])
        func unpack(_ name: String, version: String) throws -> UpdatePayload {
            let into = work.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
            return try Updater.unpack(archive, into: into, manifest: try Self.manifest(version: version, build: "9"), team: nil)
        }
        let payload = try unpack("good", version: "0.7.0")
        #expect(FileManager.default.fileExists(atPath: payload.inputMethod.path))
        #expect(FileManager.default.fileExists(atPath: payload.settingsApp.path))
        #expect(throws: UpdateError.invalidApp("AllInOneIME.app is version 0.7.0, not 0.7.1")) { try unpack("other", version: "0.7.1") }
        let whole = try Data(contentsOf: archive)
        try whole.prefix(whole.count / 2).write(to: archive)
        #expect(throws: (any Error).self) { try unpack("cut", version: "0.7.0") }
    }

    @Test func theSwapKeepsThePreviousAppsUntilCommitted() throws {
        let root = TestScratch.temporary("swap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let installed = root.appendingPathComponent("Input Methods/AllInOneIME.app"), settings = root.appendingPathComponent("Applications/AllInOneIME Settings.app")
        let newIME = root.appendingPathComponent("new/AllInOneIME.app"), newSettings = root.appendingPathComponent("new/AllInOneIME Settings.app")
        for (app, text) in [(installed, "old"), (settings, "old settings"), (newIME, "new"), (newSettings, "new settings")] {
            try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: app.appendingPathComponent("marker"))
        }
        func marker(_ app: URL) -> String? { (try? Data(contentsOf: app.appendingPathComponent("marker"))).map { String(decoding: $0, as: UTF8.self) } }

        var swap = try BundleSwap.perform(placing: [(newIME, installed), (newSettings, settings)], replacing: [installed, settings],
                                          aside: root.appendingPathComponent("previous"))
        #expect(marker(installed) == "new" && marker(settings) == "new settings")
        #expect(swap.movedAside.count == 2 && swap.placed == [installed, settings])
        try swap.rollBack(reason: "test")
        #expect(marker(installed) == "old" && marker(settings) == "old settings")

        try FileManager.default.createDirectory(at: newIME, withIntermediateDirectories: true)
        try Data("new".utf8).write(to: newIME.appendingPathComponent("marker"))
        #expect(throws: (any Error).self) {
            try BundleSwap.perform(placing: [(newIME, installed), (root.appendingPathComponent("new/missing.app"), settings)],
                                   replacing: [installed, settings], aside: root.appendingPathComponent("previous2"))
        }
        #expect(marker(installed) == "old" && marker(settings) == "old settings")

        try FileManager.default.removeItem(at: settings)
        for (app, text) in [(newIME, "new"), (newSettings, "new settings")] {
            try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: app.appendingPathComponent("marker"))
        }
        swap = try BundleSwap.perform(placing: [(newIME, installed), (newSettings, settings)], replacing: [installed, settings],
                                      aside: root.appendingPathComponent("previous3"))
        swap.commit()
        #expect(marker(installed) == "new" && marker(settings) == "new settings")
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("previous3").path))
    }

    @Test func theInstalledInputMethodIsFoundByItsBundleIDAtEitherPath() throws {
        let root = TestScratch.temporary("installed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let inputMethods = root.appendingPathComponent("Input Methods", isDirectory: true)
        let earlier = inputMethods.appendingPathComponent("AllInOneIME.app"), own = inputMethods.appendingPathComponent("AllInOneIME Input.app")
        func found(_ bundleID: String = Updater.bundleID, preferring: URL? = nil) -> String? {
            Updater.installedInputMethod(in: inputMethods, bundleID: bundleID, preferring: preferring)?.path
        }
        #expect(found() == nil)
        #expect(Updater.installedInputMethodName == "AllInOneIME Input.app" && Updater.inputMethodName == "AllInOneIME.app")

        try FakeApp.make(earlier, id: "com.example.earlier.inputmethod", version: "0.7.1.1", build: "26", sign: false)
        try FakeApp.make(inputMethods.appendingPathComponent("Other.app"), id: "com.example.other", version: "1.0", build: "1", sign: false)
        #expect(found() == nil)
        #expect(found("com.example.earlier.inputmethod") == earlier.path)

        try FileManager.default.removeItem(at: earlier)
        try FakeApp.make(earlier, id: Updater.bundleID, version: "0.7.2", build: "25", sign: false)
        #expect(found() == earlier.path)
        try FileManager.default.moveItem(at: earlier, to: own)
        #expect(found() == own.path)
        let renamed = inputMethods.appendingPathComponent("AllInOneIME copy.app")
        try FileManager.default.moveItem(at: own, to: renamed)
        #expect(found() == renamed.path)
        try FileManager.default.moveItem(at: renamed, to: own)

        try FakeApp.make(earlier, id: Updater.bundleID, version: "0.7.2", build: "25", sign: false)
        #expect(found() == own.path)
        #expect(found(preferring: earlier) == earlier.path)
        #expect(found(preferring: URL(fileURLWithPath: "/Applications/Elsewhere.app")) == own.path)
    }

    @Test func aRollBackThatCantPutAnAppBackSaysWhereItIs() throws {
        let root = TestScratch.temporary("swap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let installed = root.appendingPathComponent("Input Methods/AllInOneIME.app"), new = root.appendingPathComponent("new/AllInOneIME.app")
        for app in [installed, new] { try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true) }
        let aside = root.appendingPathComponent("previous")
        let swap = try BundleSwap.perform(placing: [(new, installed)], replacing: [installed], aside: aside)
        try FileManager.default.removeItem(at: aside)
        #expect(throws: BundleSwap.Failure.notRestored("test", folder: aside.path)) { try swap.rollBack(reason: "test") }
    }
}

enum FakeApp {
    static func make(_ app: URL, id: String, version: String, build: String, sign: Bool) throws {
        let macOS = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let executable = app.deletingPathExtension().lastPathComponent.replacingOccurrences(of: " ", with: "")
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleVersion": build,
                                   "CFBundleExecutable": executable, "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appendingPathComponent(executable))
        if sign { try run("/usr/bin/codesign", ["--force", "--sign", "-", "--identifier", id, app.path]) }
    }

    static func run(_ path: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
