import AllInOneIMECore
@testable import AllInOneIMEMac
import AllInOneIMETestSupport
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import Testing

/// Regression tests for macOS platform safety and reliability fixes.
struct AuditMacPlatformTests {
    @Test func fileOpenPolicyRevealsNonExecutableRunnableFilesOnAPFS() throws {
        let dir = TestScratch.temporary("audit-mac-09-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let jar = dir.appendingPathComponent("payload.jar")
        let py = dir.appendingPathComponent("payload.py")
        let txt = dir.appendingPathComponent("notes.txt")
        try Data("PK\u{03}\u{04}".utf8).write(to: jar)
        try Data("print('hi')\n".utf8).write(to: py)
        try Data("hello\n".utf8).write(to: txt)
        for file in [jar, py, txt] {
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        }

        #expect(FileOpenPolicy.action(for: jar, openingAppID: { _ in "com.apple.JavaLauncher" }) == .reveal)
        #expect(FileOpenPolicy.action(for: py, openingAppID: { _ in "org.python.PythonLauncher" }) == .reveal)
        #expect(FileOpenPolicy.action(for: txt, openingAppID: { _ in "com.apple.TextEdit" }) == .open)
    }

    private struct MockAXTree: AccessibilityTree {
        struct Elem {
            let id: Int
            let stringsResult: [String: String]
            let subroleAnswer: AccessibilityAnswer<String?>
            let frameResult: CGRect?
            let visibleResult: String?
            let childrenResult: [Elem]
        }
        var timeUp: Bool { false }
        func string(_ element: Elem, _ name: String) -> String? { element.stringsResult[name] }
        func answer(_ element: Elem, _ name: String) -> AccessibilityAnswer<String?> {
            name == kAXSubroleAttribute ? element.subroleAnswer : .told(element.stringsResult[name])
        }
        func answer(childrenOf element: Elem) -> AccessibilityAnswer<[Elem]> { .told(element.childrenResult) }
        func strings(_ element: Elem, _ names: [String]) -> [String: String] {
            var out: [String: String] = [:]
            for n in names { if let v = element.stringsResult[n] { out[n] = v } }
            return out
        }
        func parent(of element: Elem) -> Elem? { nil }
        func children(of element: Elem) -> [Elem] { element.childrenResult }
        func frame(of element: Elem) -> CGRect? { element.frameResult }
        func visibleText(of element: Elem) -> String? { element.visibleResult }
        func selectsText(_ element: Elem) -> Bool { false }
        func same(_ element: Elem, _ other: Elem) -> Bool { element.id == other.id }
    }

    @Test func frontWindowWalkFailsClosedOnUnansweredSubroleAndEmptyRole() {
        let winFrame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let normalField = MockAXTree.Elem(
            id: 5,
            stringsResult: [kAXRoleAttribute: kAXTextFieldRole],
            subroleAnswer: .told(nil),
            frameResult: CGRect(x: 10, y: 20, width: 200, height: 24),
            visibleResult: "NormalUserText",
            childrenResult: []
        )
        let unansweredSubroleField = MockAXTree.Elem(
            id: 2,
            stringsResult: [kAXRoleAttribute: kAXTextFieldRole],
            subroleAnswer: .unanswered,
            frameResult: CGRect(x: 10, y: 50, width: 200, height: 24),
            visibleResult: "SuperSecretPassword123!",
            childrenResult: []
        )
        let secretChild = MockAXTree.Elem(
            id: 4,
            stringsResult: [kAXRoleAttribute: kAXStaticTextRole, kAXValueAttribute: "HiddenInsideFailedRole"],
            subroleAnswer: .told(nil),
            frameResult: CGRect(x: 10, y: 90, width: 200, height: 20),
            visibleResult: nil,
            childrenResult: []
        )
        let failedRoleParent = MockAXTree.Elem(
            id: 3,
            stringsResult: [:],
            subroleAnswer: .unanswered,
            frameResult: CGRect(x: 10, y: 80, width: 300, height: 40),
            visibleResult: nil,
            childrenResult: [secretChild]
        )
        let window = MockAXTree.Elem(
            id: 1,
            stringsResult: [kAXRoleAttribute: kAXWindowRole],
            subroleAnswer: .told(nil),
            frameResult: winFrame,
            visibleResult: nil,
            childrenResult: [normalField, unansweredSubroleField, failedRoleParent]
        )
        var walk = FrontWindowWalk(tree: MockAXTree(), elements: 100)
        let rendered = String(describing: walk.read(window, title: "Login"))
        #expect(rendered.contains("NormalUserText"))
        #expect(!rendered.contains("SuperSecretPassword123!"))
        #expect(!rendered.contains("HiddenInsideFailedRole"))
    }

    @Test func detachedUpdateSpawnResetsSigTermIgnore() throws {
        let prev = signal(SIGTERM, SIG_IGN)
        defer { _ = signal(SIGTERM, prev) }

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        UpdateRelaunch.configureDetachedSpawn(&attr)

        var pid: pid_t = 0
        let raw = ["/bin/sleep", "5"]
        let argv: [UnsafeMutablePointer<CChar>?] = raw.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        let status = posix_spawn(&pid, "/bin/sleep", nil, &attr, argv, environ)
        try #require(status == 0)
        defer {
            kill(pid, SIGKILL)
            var ws: Int32 = 0
            waitpid(pid, &ws, 0)
        }
        // swiftlint:disable:next blocking_call
        Thread.sleep(forTimeInterval: 0.05)
        kill(pid, SIGTERM)
        var exited = false
        for _ in 0..<20 {
            var ws: Int32 = 0
            if waitpid(pid, &ws, WNOHANG) == pid { exited = true; break }
            // swiftlint:disable:next blocking_call
            Thread.sleep(forTimeInterval: 0.02)
        }
        #expect(exited, "child spawned with configureDetachedSpawn must honor SIGTERM")
    }

    @Test func shellEnvironmentScriptSurvivesNounset() throws {
        let marker = "__AllInOneIME_TEST__"
        let names = ["PATH", "UNSET_API_KEY_AUDIT_XYZ"]
        let script = ShellEnvironment.printScript(names: names, marker: marker)
        let gathered = try ProcessOutput.gather(URL(fileURLWithPath: "/bin/zsh"), ["-uc", script],
                                                directory: CorePaths.home, timeout: 3, processes: FoundationProcessLauncher())
        let output = String(decoding: gathered.result.output, as: UTF8.self)
        var values: [String: String] = [:]
        for part in output.components(separatedBy: marker).dropFirst().dropLast() {
            guard let eq = part.firstIndex(of: "="), names.contains(String(part[..<eq])) else { continue }
            let value = String(part[part.index(after: eq)...])
            if !value.isEmpty { values[String(part[..<eq])] = value }
        }
        #expect(gathered.result.status == 0)
        #expect(values["PATH"]?.isEmpty == false)
        #expect(values["UNSET_API_KEY_AUDIT_XYZ"] == nil)
    }

    @Test func weekStatsStoreRestoresCountsAppsWhenKeychainRecovers() async throws {
        let dir = TestScratch.temporary("audit-mac-23c-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let allowWrite = Locked(initialState: false)
        var storeKeychain = APIKeys.Keychain.inMemory()
        let realWrite = storeKeychain.write
        storeKeychain.write = { account, key, label, comment, ending, saved in
            guard allowWrite.withLock({ $0 }) else { return .failed(-25308) }
            return realWrite(account, key, label, comment, ending, saved)
        }
        let store = WeekStatsStore(applicationSupportDirectory: dir, keychain: storeKeychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.apple.Safari", usedAI: true)
        try await store.flush()
        #expect(!store.stats.countsApps, "transient keychain failure disables app counting")

        allowWrite.withLock { $0 = true }
        store.stats.recordCommand(id: "translate", source: .builtIn, bundleID: "com.apple.Notes", usedAI: true)
        try await store.flush()
        #expect(store.stats.countsApps, "successful keychain write restores app counting")
    }
}
