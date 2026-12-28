import Foundation
import os

public protocol HangWatching: AnyObject {
    func mainThreadIsAlive()
    func end()
}

public final class HangWatch: HangWatching, @unchecked Sendable {
    public static let checkEvery: TimeInterval = 1
    public static let patience: TimeInterval = 10

    private let silence = OSAllocatedUnfairLock<Silence?>(initialState: Silence(at: ProcessInfo.processInfo.systemUptime))
    private let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.hang-watch", qos: .userInteractive))

    public init(every interval: TimeInterval = HangWatch.checkEvery, patience: TimeInterval = HangWatch.patience,
                hung: @escaping @Sendable () -> Void = HangWatch.endApp) {
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [silence] in
            silence.withLock { silence in
                if silence?.isAHang(at: ProcessInfo.processInfo.systemUptime, patience: patience) == true { hung() }
            }
        }
        timer.activate()
    }

    deinit { timer.cancel() }

    public func mainThreadIsAlive() {
        silence.withLock { if $0 != nil { $0 = Silence(at: ProcessInfo.processInfo.systemUptime) } }
    }

    public func end() {
        silence.withLock { $0 = nil }
        timer.cancel()
    }

    @Sendable public static func endApp() {
        fieldLog.fault("the main thread hangs behind a window that covers the screens: ending the app takes the window away")
        abort()
    }
}

struct Silence: Sendable {
    private static let fewestChecks = 5

    private let since: TimeInterval
    private var checks = 0
    private var isTold = false

    init(at now: TimeInterval) { since = now }

    mutating func isAHang(at now: TimeInterval, patience: TimeInterval) -> Bool {
        checks += 1
        guard !isTold, checks >= Self.fewestChecks, now - since >= patience else { return false }
        isTold = true
        return true
    }
}
