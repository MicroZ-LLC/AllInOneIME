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
        let fish = dir.appendingPathComponent("run.fish")
        let txt = dir.appendingPathComponent("notes.txt")
        try Data("PK\u{03}\u{04}".utf8).write(to: jar)
        try Data("print('hi')\n".utf8).write(to: py)
        try Data("echo hi\n".utf8).write(to: fish)
        try Data("hello\n".utf8).write(to: txt)
        for file in [jar, py, fish, txt] {
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        }

        #expect(FileOpenPolicy.action(for: jar, openingAppID: { _ in "com.apple.JavaLauncher" }) == .reveal)
        #expect(FileOpenPolicy.action(for: py, openingAppID: { _ in "org.python.PythonLauncher" }) == .reveal)
        #expect(FileOpenPolicy.action(for: fish, openingAppID: { _ in "net.kovidgoyal.kitty" }) == .reveal)
        #expect(FileOpenPolicy.action(for: fish, openingAppID: { _ in "com.apple.Terminal" }) == .reveal)
        #expect(FileOpenPolicy.action(for: fish, openingAppID: { _ in "com.apple.TextEdit" }) == .open)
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

    @Test func detachedUpdateSpawnResetsSignalsMaskAndClosesInheritedFDs() throws {
        // Ignore AND block SIGTERM in the parent so the child only exits on SIGTERM if both POSIX_SPAWN_SETSIGDEF
        // and POSIX_SPAWN_SETSIGMASK (with an empty mask) are applied.
        let prev = signal(SIGTERM, SIG_IGN)
        defer { _ = signal(SIGTERM, prev) }
        var blockMask = sigset_t()
        var oldMask = sigset_t()
        sigemptyset(&blockMask)
        sigaddset(&blockMask, SIGTERM)
        try #require(pthread_sigmask(SIG_BLOCK, &blockMask, &oldMask) == 0)
        defer { _ = pthread_sigmask(SIG_SETMASK, &oldMask, nil) }

        // Create an inheritable pipe (explicitly clear FD_CLOEXEC on write end) to verify POSIX_SPAWN_CLOEXEC_DEFAULT.
        var pipeFDs: [Int32] = [-1, -1]
        try #require(pipe(&pipeFDs) == 0)
        var writeOpen = true
        defer {
            close(pipeFDs[0])
            if writeOpen { close(pipeFDs[1]) }
        }
        let fdFlags = fcntl(pipeFDs[1], F_GETFD)
        try #require(fdFlags >= 0 && fcntl(pipeFDs[1], F_SETFD, fdFlags & ~FD_CLOEXEC) == 0)

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        UpdateRelaunch.configureDetachedSpawn(&attr)

        var spawnFlags: Int16 = 0
        try #require(posix_spawnattr_getflags(&attr, &spawnFlags) == 0)
        let expectedFlags = Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK)
        #expect((spawnFlags & expectedFlags) == expectedFlags)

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

        // Closing the parent's write end must immediately yield EOF on the read end while the child is still running,
        // proving the child did not inherit the descriptor.
        close(pipeFDs[1])
        writeOpen = false
        var pfd = pollfd(fd: pipeFDs[0], events: Int16(POLLIN | POLLHUP), revents: 0)
        let ready = poll(&pfd, 1, 500)
        #expect(ready == 1, "pipe read end must observe EOF immediately when child closed inherited FDs")
        var byte: UInt8 = 0
        #expect(read(pipeFDs[0], &byte, 1) == 0)
        var stillRunning: Int32 = 0
        #expect(waitpid(pid, &stillRunning, WNOHANG) == 0, "child must still be running when pipe EOF is observed")

        kill(pid, SIGTERM)
        var exited = false
        for _ in 0..<25 {
            var ws: Int32 = 0
            if waitpid(pid, &ws, WNOHANG) == pid { exited = true; break }
            // swiftlint:disable:next blocking_call
            Thread.sleep(forTimeInterval: 0.02)
        }
        #expect(exited, "child spawned with configureDetachedSpawn must honor SIGTERM with default action and cleared mask")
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
}
