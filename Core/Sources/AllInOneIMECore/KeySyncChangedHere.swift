import Foundation

extension KeySync {
    /// Remove… and saves on this Mac (`Stores.store`) against the keys moving meanwhile (`merge`, on the sync queue): a
    /// key removed while keys move isn't put back, nor one saved here written over by a stale copy, and neither ever waits
    /// under a lock for the other's keychain calls. A save is made on the main thread, where typing is: it never waits for
    /// a move, only takes the lock for a moment to count. The lock is never held across a keychain call (nor across
    /// `wait`, which lets it go); a move waits only for a change already being made, on its own thread.
    ///
    /// Each change is counted as it starts and again as it ends, by account (`changed`), and is in flight between. A move
    /// notes the count before it reads anything that says what to move (`now`, its `since`), and writes an account only
    /// when no change of it is in flight and none started since; it holds the account (`writing`) from then until its
    /// writes are done. A change that starts while the account is held may reach the keychain before or after the move's
    /// writes, which nothing here can tell: once it went through it hands itself over (`redo`), and the move, its writes
    /// done, waits until no change of the account is in flight, then makes the latest one handed over again (and again
    /// while more are handed over meanwhile) before it lets the account go. So whatever order the keychain saw them in,
    /// an account ends as this Mac's last change left it:
    /// - a change that started before the move came to the account was seen then (in flight, or since `since`): the move
    ///   leaves the account alone;
    /// - one that started while the move held the account is made again after the move's last write, the latest last;
    /// - one that starts once the move let go reaches the keychain after all of the move's writes.
    /// A move never takes an account while a change of it is in flight, so a change finds the account held when it ends
    /// exactly when it was held as it started.
    final class ChangedHere: @unchecked Sendable {
        /// What a move did with an account (`write`).
        enum Written: Equatable { case skipped, written, madeAgain }

        private let condition = NSCondition()
        private var count = 0
        /// The count when each account's last change started or ended.
        private var changed: [String: Int] = [:]
        /// The changes of each account being made now.
        private var inFlight: [String: Int] = [:]
        /// The accounts a move holds (`write`).
        private var writing: Set<String> = []
        /// The last change of each held account that went through while it was held, to be made again.
        private var redo: [String: @Sendable () -> Void] = [:]

        /// The count now: a move that notes it before it reads anything leaves alone each account changed here since.
        func now() -> Int { locked { count } }

        /// Non-blocking check: whether `account` changed here since `since`, is changing now, or is held by a move.
        func wasChanged(_ account: String, since: Int) -> Bool {
            locked { inFlight[account] != nil || writing.contains(account) || changed[account].map({ $0 > since }) ?? false }
        }

        /// `change`, a save or Remove… of `account` (`made`: it went through), counted; made again by a move that held the
        /// account meanwhile, once the move's writes are done. Never waits for a move.
        func change<Result>(_ account: String, made: (Result) -> Bool, _ change: @escaping @Sendable () -> Result) -> Result {
            locked {
                count += 1
                changed[account] = count
                inFlight[account, default: 0] += 1
            }
            let result = change()
            locked {
                count += 1
                changed[account] = count
                inFlight[account] = inFlight[account].flatMap { $0 > 1 ? $0 - 1 : nil }
                if writing.contains(account), made(result) { redo[account] = { _ = change() } }
                condition.broadcast()
            }
            return result
        }

        /// A move's `writes` of `account`, unless it was changed here since `since`, is being changed, is another move's,
        /// or `stop` says so: `skipped` then, nothing written. A change made meanwhile is made again after them
        /// (`madeAgain`), also when they throw.
        func write(_ account: String, since: Int, unless stop: () -> Bool, _ writes: () throws -> Void) throws -> Written {
            guard !stop() else { return .skipped }
            let held = locked { () -> Bool in
                guard inFlight[account] == nil, !writing.contains(account), changed[account].map({ $0 <= since }) ?? true else {
                    return false
                }
                writing.insert(account)
                return true
            }
            guard held else { return .skipped }
            do {
                try writes()
            } catch {
                _ = letGo(account)
                throw error
            }
            return letGo(account) ? .madeAgain : .written
        }

        /// `account`'s change handed over while a move held it made again, the latest, once none is in flight (again while
        /// more are handed over meanwhile); then the account let go. True when one was made again.
        private func letGo(_ account: String) -> Bool {
            var madeAgain = false
            while true {
                condition.lock()
                // On the thread that moves keys (the sync queue; the self-test's), never one that saves: waits for a
                // change already being made to end.
                // swiftlint:disable:next blocking_call
                while inFlight[account] != nil { condition.wait() }
                guard let change = redo.removeValue(forKey: account) else {
                    writing.remove(account)
                    condition.unlock()
                    return madeAgain
                }
                condition.unlock()
                change()
                madeAgain = true
            }
        }

        private func locked<R>(_ body: () throws -> R) rethrows -> R {
            condition.lock()
            defer { condition.unlock() }
            return try body()
        }
    }
}
