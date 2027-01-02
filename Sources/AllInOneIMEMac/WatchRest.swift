struct WatchRest: Sendable {
    private var mainSleeps = false
    private var answeredSinceWaking = false
    private(set) var isResting = false

    mutating func wokeUp() -> Bool {
        defer { (mainSleeps, answeredSinceWaking, isResting) = (false, false, false) }
        return isResting
    }

    mutating func answered() { answeredSinceWaking = true }

    mutating func fellAsleep() { mainSleeps = true }

    mutating func startsNow() -> Bool {
        isResting = mainSleeps && answeredSinceWaking
        return isResting
    }
}
