import Foundation

struct ChildPatience {
    private let quiet: TimeInterval
    private let atMost: TimeInterval
    private let started: Date
    private var progress = 0
    private var lastProgress: Date

    init(quiet: TimeInterval, atMost: TimeInterval, now: Date = Date()) {
        (self.quiet, self.atMost, started, lastProgress) = (quiet, atMost, now, now)
    }

    mutating func isOver(progress seen: Int, now: Date = Date()) -> Bool {
        if seen != progress { (progress, lastProgress) = (seen, now) }
        return now.timeIntervalSince(lastProgress) >= quiet || now.timeIntervalSince(started) >= atMost
    }
}
