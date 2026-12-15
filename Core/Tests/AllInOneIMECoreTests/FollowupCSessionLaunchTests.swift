import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// Follow-up C of 0.7.8's freeze audit (the review of #312), starting an agent's process:
/// - A start whose program won't launch (`ProcessLauncher.launch` throws: `claude` gone since it was found, not
///   executable) must leave nothing open. `ProcessClaudeSessionLauncher.start` makes its standard input's writer
///   (`PipeWriter`, a `DispatchIO` channel over the pipe's write end) before the launch, and never closes it when the
///   launch throws: each failed start might keep a descriptor, until the input method has none left.
/// - The user's provider settings are copied into the session's folder before each start
///   (`ClaudeSessionStore.writeProviderSettings(from:)`), outside any lock: two starts at once write the same file at
///   the same time. One that read the user's settings.json before it changed, and is slower to write (a long `env`), may
///   leave the older settings in the folder after the newer start has written the newer ones: the processes started
///   after the change get the settings from before it.
struct FollowupCSessionLaunchTests {
    let folder = TestScratch.temporary("followupc-session-launch-\(UUID().uuidString)")

    // MARK: - A failed start's descriptors

    #if !os(Windows)
    /// A launcher whose programs never launch: `launch` throws, keeping nothing of what it was given (as Foundation's
    /// `Process.run` does for a program that is gone).
    final class RefusingLauncher: ProcessLauncher, @unchecked Sendable {
        struct Refused: Error {}
        private let tries = Locked(initialState: 0)

        var launches: Int { tries.withLock { $0 } }
        var canLaunch: Bool { true }
        var environment: [String: String] { [:] }
        var loginEnvironment: [String: String] { [:] }
        func isRunnable(_ program: URL) -> Bool { true }

        func launch(_ spec: LaunchSpec) throws -> any LaunchedProcess {
            tries.withLock { $0 += 1 }
            throw Refused()
        }
    }

    /// The descriptors this process has open now (-1: no list of them).
    static func openDescriptors() -> Int {
        for folder in ["/proc/self/fd", "/dev/fd"] {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: folder) { return names.count }
        }
        return -1
    }

    /// The most descriptors this process may have open (its soft limit).
    static func descriptorLimit() -> Int {
        let limit = sysconf(Int32(_SC_OPEN_MAX))
        return limit > 0 ? limit : Int(Int32.max)
    }

    /// `body` with what it leaves to be released at the end of its pool released then (Foundation's objects on Apple's
    /// systems), so that what stays open after it is what it keeps.
    static func drained(_ body: () -> Void) {
        #if canImport(Darwin)
        autoreleasepool(invoking: body)
        #else
        body()
        #endif
    }

    /// Many starts that fail to launch (a `claude` that went away, each question trying again) leave no more descriptors
    /// open than before them: each makes three pipes, six descriptors, and the standard input's writer isn't closed
    /// when the launch throws (only let go). The bound leaves room for what the other tests open meanwhile; a start that
    /// kept its pipes would leave six open each.
    @Test func startsThatFailToLaunchLeaveNoDescriptorsOpen() async throws {
        let platform = RefusingLauncher()
        let launcher = ProcessClaudeSessionLauncher(processes: platform, executable: { URL(fileURLWithPath: "/bin/sh") },
                                                    environment: { [:] })
        let failures = Locked(initialState: [String]())
        let start = { [folder] in
            Self.drained {
                do {
                    _ = try launcher.start(["--print"], in: folder, output: { _ in }, exited: { _, _ in })
                    failures.withLock { $0.append("started though its launch threw") }
                } catch let error as ClaudeSessionError {
                    if case .cannotLaunch = error { return }
                    failures.withLock { $0.append("\(error)") }
                } catch {
                    failures.withLock { $0.append("\(error)") }
                }
            }
        }
        start()  // what a first start sets up once (dispatch's queues for the writer) isn't counted
        let before = Self.openDescriptors()
        try #require(before > 0, "no list of this process's descriptors")
        // Never near the process's limit, even if each start kept all six of its descriptors: the other tests share it.
        let starts = min(200, (Self.descriptorLimit() - before - 256) / 6)
        try #require(starts >= 20, "too few descriptors left to start: \(before) open of \(Self.descriptorLimit())")
        for _ in 0..<starts { start() }
        #expect(platform.launches == starts + 1)
        #expect(failures.withLock { $0 }.isEmpty, "\(failures.withLock { $0 }.prefix(3))")

        let slack = 60
        let settled = await Timing.eventually(within: 5) { Self.openDescriptors() < before + slack }
        #expect(settled, """
            \(Self.openDescriptors() - before) more descriptors open after \(starts) starts that failed to launch \
            (\(before) before them)
            """)
    }
    #endif

    // MARK: - The provider settings file, written by two starts at once

    /// Variables of 24 characters each, made once: an `env` of thousands of them is slow to read and write.
    static let filler = (0..<20_000).map { (String(format: "FILLER_%06d", $0), String(repeating: "x", count: 24)) }

    /// A settings.json whose provider settings are its `env` (`ROUND` set to `round`, and the first `filler` of
    /// `Self.filler`) and nothing else.
    static func userSettings(_ round: String, filler: Int = 0) throws -> Data {
        var env = Dictionary(uniqueKeysWithValues: Self.filler.prefix(filler))
        env["ROUND"] = round
        return try JSONSerialization.data(withJSONObject: ["env": env, "theme": "dark"], options: [.sortedKeys])
    }

    /// The provider settings file: its content, mode, and whether it parses as a JSON object.
    static func written(_ file: URL) -> (data: Data?, mode: Int?, parses: Bool) {
        let data = try? Data(contentsOf: file)
        let mode = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
        let parses = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } is [String: Any]
        return (data, mode, parses)
    }

    /// One start copies the user's settings while they have a long `env` (its read and write take a while); meanwhile
    /// the user changes them (a short `env`) and another start copies the new ones, and finishes first. Once both have
    /// returned, the folder must hold the newer settings, as it would had the two been one after the other (the second
    /// reading the file as it is then): the slower write must not land the older settings over the newer. Tried in
    /// several rounds, the change made a little later after the first start in each: none may end with the older.
    @Test func twoStartsAtOnceLeaveTheNewestProviderSettings() async throws {
        let store = ClaudeSessionStore(directory: folder.appendingPathComponent("session"), files: [])
        let user = folder.appendingPathComponent("settings.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var stale: [String] = []
        for round in 0..<8 {
            let older = try Self.userSettings("older \(round)", filler: 20_000), newer = try Self.userSettings("newer \(round)")
            try older.write(to: user, options: .atomic)
            let delay = [0.5, 1.0, 2.0, 4.0][round % 4] / 1_000
            let begun = Locked(initialState: false)
            let slow = Task.detached { () -> URL? in
                begun.withLock { $0 = true }
                return store.writeProviderSettings(from: user)
            }
            let quick = Task.detached { () throws -> URL? in
                while !begun.withLock({ $0 }) { await Task.yield() }
                usleep(UInt32(delay * 1_000_000))
                try newer.write(to: user, options: .atomic)
                return store.writeProviderSettings(from: user)
            }
            let (first, second) = (await slow.value, try await quick.value)
            #expect(first != nil && second != nil, "round \(round): a start got no settings file")
            let file = try #require(second ?? first)
            let now = Self.written(file)
            #expect(now.mode == 0o600, "round \(round): the provider settings file's mode is \(String(now.mode ?? -1, radix: 8))")
            #expect(now.parses, "round \(round): the provider settings file isn't a JSON object")
            if now.data != ClaudeSession.providerSettings(newer) {
                let older = now.data.map { $0 == ClaudeSession.providerSettings(older) } ?? false
                stale.append("round \(round) (\(delay * 1_000) ms): \(older ? "the older settings" : "neither")")
            }
        }
        #expect(stale.isEmpty, "the folder kept settings from before the user's change: \(stale)")
    }

    /// Many starts at once with the user's settings as they are (unchanged): each gets the file, and it holds the
    /// settings, readable by the user only, whole.
    @Test func startsAtOnceEachGetTheWholeProviderSettings() async throws {
        let store = ClaudeSessionStore(directory: folder.appendingPathComponent("session"), files: [])
        let user = folder.appendingPathComponent("settings.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = try Self.userSettings("as it is", filler: 500)
        try settings.write(to: user, options: .atomic)
        let missing = Locked(initialState: 0)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<40 {
                        if store.writeProviderSettings(from: user) == nil { missing.withLock { $0 += 1 } }
                    }
                }
            }
        }
        #expect(missing.withLock { $0 } == 0, "\(missing.withLock { $0 }) of 320 starts got no settings file")
        let now = Self.written(store.providerSettingsFile)
        #expect(now.data == ClaudeSession.providerSettings(settings), "the file doesn't hold the user's provider settings")
        #expect(now.mode == 0o600, "its mode is \(String(now.mode ?? -1, radix: 8))")
        #expect(now.parses)
    }
}
