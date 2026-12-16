import AllInOneIMECore
import Foundation

extension RimeService {
    struct SessionState {
        var generation = 0
        var lastDuration: TimeInterval = 0
        var lastGeneration: Int?
        var prewarms = false
        var prepared: RimeSession?
        var shuttingDown = false
        /// Sessions' calls into librime under way (`enterSession`).
        var calls = 0
    }

    private static let prewarmQueue = DispatchQueue(label: "AllInOneIME.rimePrewarm", qos: .utility)

    /// Bumped by redeploy and sync so older sessions are marked stale and prewarming runs for the new generation.
    public var generation: Int { sessionState.withLock { $0.generation } }

    /// Time spent creating the last session, including the first after a sync or redeploy.
    var lastSessionDuration: TimeInterval { sessionState.withLock { $0.lastDuration } }

    var isShuttingDown: Bool { sessionState.withLock { $0.shuttingDown } }

    func bumpGeneration() {
        let (stale, requested): (RimeSession?, Int?) = sessionState.withLock { state in
            state.generation += 1
            let previous = state.prepared
            state.prepared = nil
            return (previous, state.prewarms && !state.shuttingDown ? state.generation : nil)
        }
        _ = stale
        if let requested { schedulePrepare(requested) }
    }

    /// Every session dropped, as a redeploy or a sync of the learned words starts: never while the prewarm queue makes
    /// one (`sessionCreateLock`), which librime's cleanup would race.
    func dropSessions() {
        sessionCreateLock.lock()
        defer { sessionCreateLock.unlock() }
        bumpGeneration()
        api.pointee.cleanup_all_sessions()
    }

    /// Stops future prewarming and blocks new session creation while librime is shutting down.
    func beginShutdown() {
        sessionState.withLock { $0.shuttingDown = true }
    }

    /// A call into librime for a session of `generation` begun (`RimeSession`'s check and its call, both): false, none
    /// made, for one of an older generation (librime dropped it) or once librime is ending. librime ends only once every
    /// call begun has ended (`leaveSession`, `sessionCalls`): a key on the main thread never runs into librime while a
    /// quit (SIGTERM's) finalizes it on a worker.
    func enterSession(_ generation: Int) -> Bool {
        sessionState.withLock { state in
            guard !state.shuttingDown, generation == state.generation else { return false }
            state.calls += 1
            return true
        }
    }

    /// The call `enterSession` began is over.
    func leaveSession() {
        sessionState.withLock { $0.calls -= 1 }
    }

    /// Sessions' calls into librime under way.
    var sessionCalls: Int { sessionState.withLock { $0.calls } }

    /// Waits on the shutdown worker for any in-flight off-main `create_session()` before finalizing librime.
    func waitForSessionCreation() {
        sessionCreateLock.lock()
        sessionCreateLock.unlock()
    }

    /// Called once by the input method on readiness. Helpers that only deploy need no session.
    public func prewarmSession() {
        guard isStarted else { return }
        let requested: Int? = sessionState.withLock { state in
            guard !state.prewarms, !state.shuttingDown else { return nil }
            state.prewarms = true
            return state.generation
        }
        if let requested { schedulePrepare(requested) }
    }

    private func schedulePrepare(_ requested: Int, after delay: TimeInterval = 0) {
        let work = { RimeService.shared.prepareIfNeeded(requested) }
        if delay > 0 {
            Self.prewarmQueue.asyncAfter(deadline: .now() + delay, execute: work)
        } else {
            Self.prewarmQueue.async(execute: work)
        }
    }

    /// Create one session per generation off the main thread. If a key got there first, it already made one.
    func prepareIfNeeded(_ requested: Int) {
        guard shouldPrepare(requested) else { return }
        guard isReady else { return schedulePrepare(requested, after: 0.05) }
        sessionCreateLock.lock()
        guard shouldPrepare(requested) else { return sessionCreateLock.unlock() }
        guard isReady else {
            sessionCreateLock.unlock()
            return schedulePrepare(requested, after: 0.05)
        }
        let session = createSession(for: requested)
        let dropped: RimeSession? = sessionState.withLock { state in
            guard let session, requested == state.generation, !state.shuttingDown, state.prepared == nil else {
                return session
            }
            state.prepared = session
            return nil
        }
        sessionCreateLock.unlock()
        _ = dropped
    }

    private func shouldPrepare(_ requested: Int) -> Bool {
        sessionState.withLock { state in
            state.prewarms && !state.shuttingDown && requested == state.generation && state.lastGeneration != requested
        }
    }

    public func makeSession() -> RimeSession? {
        guard isReady else { return nil }
        sessionCreateLock.lock()
        defer { sessionCreateLock.unlock() }
        guard isReady else { return nil }
        if let prepared = sessionState.withLock({ state -> RimeSession? in
            let session = state.prepared
            state.prepared = nil
            return session
        }), prepared.isValid {
            return prepared
        }
        return createSession(for: generation)
    }

    private func createSession(for requested: Int) -> RimeSession? {
        let start = DispatchTime.now().uptimeNanoseconds
        let session = RimeSession(api: api, generation: requested)
        let duration = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
        sessionState.withLock { state in
            state.lastDuration = duration
            if session != nil { state.lastGeneration = requested }
        }
        Self.log.info(String(format: "librime session creation took %.2f ms (generation %d)", duration * 1000, requested))
        return session
    }

    /// Schema in use for new sessions (for status output).
    public func currentSchemaName() -> String? {
        guard let session = makeSession() else { return nil }
        var buffer = [CChar](repeating: 0, count: 256)
        // One byte short: librime copies the id with strncpy, which leaves no NUL after one that fills what it is told
        // (String(cString:) of the buffer would trap); the last byte stays 0, and a longer id comes back cut.
        guard api.pointee.get_current_schema(session.id, &buffer, buffer.count - 1) != 0 else { return nil }
        return String(cString: buffer)
    }
}
