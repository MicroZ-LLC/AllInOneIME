import AllInOneIMECore
import AllInOneIMETestSupport
import Darwin
import Foundation
import Testing
@testable import AllInOneIMERime

private enum StillAtWork {
    static let original = RimeService.shared.api.pointee
    static let entered = DispatchSemaphore(value: 0)
    static let release = DispatchSemaphore(value: 0)
    static let over = DispatchSemaphore(value: 0)

    static func hold() {
        entered.signal()
        release.wait()
    }
}

@Suite(.enabled(if: RimeWorker.scenario == nil))
struct RimeEndedBeforeExitAcceptanceTests {
    static let limit: TimeInterval = 0.3
    static let held = ["start", "deployment", "finalize", "sync", "session"]

    private func run(_ stage: String) throws {
        let root = TestScratch.temporary("rime-ended-before-exit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run(Self.scenario(stage), root: root)
    }

    @Test(.timeLimit(.minutes(5)), arguments: ["ended", "ended-within-the-limit"])
    func itTurnsTrueOnceLibrimeWasEnded(_ stage: String) throws { try run(stage) }

    @Test(.timeLimit(.minutes(5)))
    func itIsTrueWhenLibrimeWasNeverStarted() throws { try run("never-started") }

    @Test(.timeLimit(.minutes(5)), arguments: held)
    func itStaysFalseWhenWorkWasStillUnderWayAtTheLimitEvenOnceThatWorkIsDone(_ stage: String) throws { try run(stage) }

    @Test(.timeLimit(.minutes(5)), .enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
    func itStaysFalseWhenARealDeploymentIsUnderWayAtTheLimit() throws { try run("real-deployment") }

    private static func scenario(_ stage: String) -> String { "ended-before-exit-\(stage)" }

    private static func startOnAnEmptyFolder(_ root: URL) throws {
        let data = root.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try RimeService.shared.start(sharedDataDir: data, userDataDir: root.appendingPathComponent("user"), logDir: root)
        try #require(RimeService.shared.waitUntilReady(timeout: 30))
        _ = StillAtWork.original
    }

    private static func leave(_ stage: String) -> Never {
        print("RIME_WORKER_FINISHED:\(scenario(stage))")
        fflush(stdout)
        _exit(0)
    }

    private static func holdUp(_ stage: String) throws {
        let service = RimeService.shared
        let api = service.api
        switch stage {
        case "start":
            Thread.detachNewThread {
                RimeService.shared.startLock.lock()
                StillAtWork.hold()
                RimeService.shared.startLock.unlock()
                StillAtWork.over.signal()
            }
        case "deployment":
            api.pointee.join_maintenance_thread = {
                StillAtWork.hold()
                StillAtWork.original.join_maintenance_thread()
            }
            api.pointee.finalize = {
                StillAtWork.original.finalize()
                StillAtWork.over.signal()
            }
        case "finalize":
            api.pointee.finalize = {
                StillAtWork.hold()
                StillAtWork.original.finalize()
                StillAtWork.over.signal()
            }
        case "sync":
            api.pointee.run_task = { task in
                if let task, String(cString: task) == "user_dict_sync" { StillAtWork.hold() }
                return StillAtWork.original.run_task(task)
            }
            try #require(service.syncUserData())
            Thread.detachNewThread {
                while RimeService.shared.isSyncing { Thread.sleep(forTimeInterval: 0.01) }
                StillAtWork.over.signal()
            }
        case "session":
            try #require(service.enterSession(service.sessionState.withLock { $0.generation }))
            Thread.detachNewThread {
                StillAtWork.hold()
                RimeService.shared.leaveSession()
                StillAtWork.over.signal()
            }
        default: Issue.record("unknown stage \(stage)")
        }
    }

    private static func checkHeldUp(_ stage: String, root: URL) throws {
        if stage != "start" { try startOnAnEmptyFolder(root) }
        try holdUp(stage)
        let heldInTheQuit = stage == "deployment" || stage == "finalize"
        if !heldInTheQuit { try #require(StillAtWork.entered.wait(timeout: .now() + 10) == .success) }
        try #require(!RimeService.endedBeforeExit)
        RimeService.exitWaitLimit = limit
        RimeService.shutDownBeforeExit()
        if heldInTheQuit { try #require(StillAtWork.entered.wait(timeout: .now() + 10) == .success) }
        try #require(!RimeService.endedBeforeExit, "true with the \(stage) still at work")
        StillAtWork.release.signal()
        try #require(StillAtWork.over.wait(timeout: .now() + 30) == .success)
        Thread.sleep(forTimeInterval: 0.2)
        try #require(!RimeService.endedBeforeExit, "true once the \(stage) was done, after the limit")
        RimeService.shutDownBeforeExit()
        try #require(!RimeService.endedBeforeExit, "true after a second call")
        leave(stage)
    }

    private static func checkEnded(_ stage: String, limit: TimeInterval?, root: URL) throws {
        try startOnAnEmptyFolder(root)
        RimeService.shared.api.pointee.finalize = {
            guard !RimeService.endedBeforeExit else { _exit(5) }
            StillAtWork.original.finalize()
            StillAtWork.over.signal()
        }
        try #require(!RimeService.endedBeforeExit, "true before anything ended librime")
        RimeService.exitWaitLimit = limit
        RimeService.shutDownBeforeExit()
        try #require(StillAtWork.over.wait(timeout: .now()) == .success, "librime wasn't finalized")
        try #require(RimeService.endedBeforeExit)
        leave(stage)
    }

    private static func checkRealDeployment(root: URL) throws {
        let service = RimeService.shared
        let notPrebuilt = root.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.copyItem(at: RimeFixture.sharedData, to: notPrebuilt)
        try FileManager.default.removeItem(at: notPrebuilt.appendingPathComponent("build"))
        try service.start(sharedDataDir: notPrebuilt, userDataDir: root.appendingPathComponent("Rime", isDirectory: true),
                          logDir: nil, fullCheck: true)
        let deadline = Date().addingTimeInterval(30)
        while service.deploymentStatus != .deploying, Date() < deadline { usleep(100) }
        try #require(service.deploymentStatus == .deploying)
        RimeService.exitWaitLimit = limit
        RimeService.shutDownBeforeExit()
        try #require(service.deploymentStatus == .deploying, "the deployment ended within the limit: nothing was tested")
        try #require(!RimeService.endedBeforeExit)
        leave("real-deployment")
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = {
        var all: [String: @Sendable (URL) throws -> Void] = [
            scenario("ended"): { try checkEnded("ended", limit: nil, root: $0) },
            scenario("ended-within-the-limit"): { try checkEnded("ended-within-the-limit", limit: 20, root: $0) },
            scenario("never-started"): { _ in
                RimeService.exitWaitLimit = limit
                RimeService.shutDownBeforeExit()
                try #require(!RimeService.shared.isStarted)
                try #require(RimeService.endedBeforeExit)
                leave("never-started")
            },
            scenario("real-deployment"): { try checkRealDeployment(root: $0) },
        ]
        for stage in held { all[scenario(stage)] = { try checkHeldUp(stage, root: $0) } }
        return all
    }()
}
