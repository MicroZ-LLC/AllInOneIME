struct WatchRest: Sendable {
    private var depth: Int
    private var mainSleeps = false
    private var queueAnswers = false
    private(set) var isResting = false

    init(insideRunLoop: Bool = false) { depth = insideRunLoop ? 1 : 0 }

    mutating func wokeUp() -> Bool {
        defer { (mainSleeps, isResting) = (false, false) }
        return isResting
    }

    mutating func entered() -> Bool {
        depth += 1
        if depth > 1 { queueAnswers = false }
        return wokeUp()
    }

    mutating func exited() { depth = max(depth - 1, 0) }

    mutating func answered() { queueAnswers = true }

    mutating func fellAsleep() { mainSleeps = true }

    mutating func startsNow() -> Bool {
        isResting = mainSleeps && queueAnswers
        return isResting
    }
}
