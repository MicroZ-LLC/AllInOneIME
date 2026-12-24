import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

enum LibrimeCalls {
    static let original = RimeService.shared.api.pointee
    static let calls = Locked<[String]>(initialState: [])
    static let watcher = Locked<(@Sendable (String) -> Void)?>(initialState: nil)
    static let keyArrived = DispatchSemaphore(value: 0), keyMayGoOn = DispatchSemaphore(value: 0)

    static var heard: [String] { calls.withLock { $0 } }
    static func note(_ call: String) {
        calls.withLock { $0.append(call) }
        watcher.withLock { $0 }?(call)
    }

    static func listen() {
        _ = original
        let api = RimeService.shared.api
        api.pointee.finalize = {
            LibrimeCalls.note("ended")
            LibrimeCalls.original.finalize()
        }
        api.pointee.initialize = { traits in
            LibrimeCalls.note("started")
            LibrimeCalls.original.initialize(traits)
        }
        api.pointee.start_maintenance = { full in
            LibrimeCalls.note("deploys")
            return LibrimeCalls.original.start_maintenance(full)
        }
    }

    static func holdAKey(in session: RimeSession) -> () -> Void {
        let api = RimeService.shared.api, ended = DispatchSemaphore(value: 0)
        api.pointee.process_key = { session, key, mask in
            LibrimeCalls.keyArrived.signal()
            LibrimeCalls.keyMayGoOn.wait()
            defer { LibrimeCalls.note("the key is typed") }
            return LibrimeCalls.original.process_key(session, key, mask)
        }
        DispatchQueue.global().async {
            _ = session.processKey(0x6E, mask: 0)
            ended.signal()
        }
        keyArrived.wait()
        api.pointee.process_key = original.process_key
        return {
            keyMayGoOn.signal()
            ended.wait()
        }
    }
}

@Suite("A redeploy ends librime and starts it again", .enabled(if: RimePackOnTrial.runs, RimePackOnTrial.needs))
struct RimeRestartAcceptanceTests {
    typealias Rime = RimePackOnTrial

    @Test func itWaitsUntilTheKeyInHandIsTyped() throws { try Rime.run("restart-waits-for-a-key") }
    @Test func onceTheQuitHasBegunLibrimeIsNotStartedAgain() throws { try Rime.run("restart-after-the-quit-began") }
    @Test func aQuitDuringTheRestartWaitsForItAndIsTheLastToEndLibrime() throws { try Rime.run("quit-during-the-restart") }
    @Test func afterEachRestartTheResultOfTheDeploymentIsKnown() throws { try Rime.run("restart-and-the-result") }
    @Test func onlyARestartThatDidNotEndIsTakenForACrashAtTheNextStart() throws { try Rime.run("restart-and-the-trail") }

    private static func unfinishedStep(_ root: URL) -> String {
        RimeService.trail.flush()
        let trail = root.appendingPathComponent("logs/" + RimeStartTrail.fileName(pid: ProcessInfo.processInfo.processIdentifier))
        guard let text = try? String(contentsOf: trail, encoding: .utf8) else { return "no trail" }
        return RimeStartTrail.unfinished(text) ?? "none"
    }

    static let scenarios: [String: Rime.Scenario] = [
        "restart-waits-for-a-key": { root in
            let rime = try Rime.started(root), service = RimeService.shared, session = try rime.session()
            LibrimeCalls.listen()
            let letGo = LibrimeCalls.holdAKey(in: session)
            service.redeploy()
            #expect(!service.isReady)
            #expect(!service.waitUntilReady(timeout: 0.5))
            #expect(LibrimeCalls.heard == [], "librime wasn't left alone while it had a key in hand")
            letGo()
            try rime.waitUntilReady()
            #expect(LibrimeCalls.heard == ["the key is typed", "ended", "started", "deploys"])
            #expect(service.deploymentStatus == .succeeded)
            #expect(!session.isValid && !session.processKey(0x6E, mask: 0) && session.snapshot().candidates.isEmpty)
            #expect(try rime.shown("nihao").contains("你好"))
        },

        "restart-after-the-quit-began": { root in
            let rime = try Rime.started(root), service = RimeService.shared, session = try rime.session()
            LibrimeCalls.listen()
            let letGo = LibrimeCalls.holdAKey(in: session)
            service.redeploy()
            service.beginShutdown()
            letGo()
            #expect(!service.waitUntilReady(timeout: 0.5))
            service.redeploy()
            #expect(!service.waitUntilReady(timeout: 0.3))
            #expect(LibrimeCalls.heard == ["the key is typed"], "asked for before the quit and after it began")
            RimeService.shutDownBeforeExit()
            service.redeploy()
            #expect(!service.waitUntilReady(timeout: 0.3))
            #expect(LibrimeCalls.heard == ["the key is typed", "ended"])
        },

        "quit-during-the-restart": { root in
            _ = try Rime.started(root)
            let service = RimeService.shared, quit = DispatchSemaphore(value: 0)
            LibrimeCalls.listen()
            service.beforeMaintenance = {
                Thread.detachNewThread {
                    RimeService.shutDownBeforeExit()
                    quit.signal()
                }
                while !RimeService.shared.isShuttingDown { Thread.sleep(forTimeInterval: 0.005) }
                Thread.sleep(forTimeInterval: 0.3)
            }
            service.redeploy()
            #expect(quit.wait(timeout: .now() + 120) == .success, "the quit never ended")
            #expect(LibrimeCalls.heard == ["ended", "started", "deploys", "ended"])
            #expect(!service.isReady)
        },

        "restart-and-the-result": { root in
            let rime = try Rime.started(root), service = RimeService.shared, newYear = try rime.shown("N20250129")
            try #require(newYear.contains { $0.contains("正月初一") }, "the control, the pack's calendar: \(newYear)")
            #expect(try rime.takes("1.2.0", onTrial: false))
            #expect(service.deploymentStatus == .succeeded)
            #expect(try rime.takes("1.3.0", onTrial: false, changed: Rime.namingAMissingDictionary(.full)))
            #expect(service.deploymentStatus == .failed, "a dictionary is missing")
            #expect(try rime.takes("1.4.0", onTrial: false))
            #expect(service.deploymentStatus == .succeeded)
            #expect(try rime.shown("nihao").contains("你好"))
            #expect(try rime.shown("N20250129") == newYear, "the scripts and their data work as before")
        },

        "restart-and-the-trail": { root in
            let rime = try Rime.started(root), during = Locked<[String]>(initialState: [])
            #expect(unfinishedStep(root) == "none", "the control, the start went well")
            LibrimeCalls.listen()
            LibrimeCalls.watcher.withLock { $0 = { call in during.withLock { $0.append("\(call): \(unfinishedStep(root))") } } }
            RimeService.shared.redeploy()
            try rime.waitUntilReady()
            let told = during.withLock { $0 }
            #expect(told.count == 3 && !told.contains { $0.hasSuffix(": none") }, "a crash in the restart is told: \(told)")
            #expect(unfinishedStep(root) == "none", "the next start would log a crash or a kill that never was")
        },
    ]
}
