import Foundation

extension RimeService {
    /// Called once by the input method on readiness. Helpers that only deploy need no session.
    public func prewarmSession() {
        guard isStarted, !prewarmsSessions else { return }
        prewarmsSessions = true
        prepareIfNeeded(generation)
    }

    /// Create one session per generation ahead of typing. If a key got there first, it already made one.
    func prepareIfNeeded(_ requested: Int) {
        guard prewarmsSessions, requested == generation, lastSessionGeneration != requested else { return }
        guard isReady else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                RimeService.shared.prepareIfNeeded(requested)
            }
            return
        }
        preparedSession = createSession()
    }

    public func makeSession() -> RimeSession? {
        guard isReady else { return nil }
        if let prepared = preparedSession {
            preparedSession = nil
            if prepared.isValid { return prepared }
        }
        return createSession()
    }

    private func createSession() -> RimeSession? {
        let start = DispatchTime.now().uptimeNanoseconds
        let session = RimeSession(api: api, generation: generation)
        lastSessionDuration = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
        lastSessionGeneration = generation
        Self.log.info(String(format: "librime session creation took %.2f ms (generation %d)", lastSessionDuration * 1000, generation))
        return session
    }

    /// Schema in use for new sessions (for status output).
    public func currentSchemaName() -> String? {
        guard let session = makeSession() else { return nil }
        var buffer = [CChar](repeating: 0, count: 256)
        guard api.pointee.get_current_schema(session.id, &buffer, buffer.count) != 0 else { return nil }
        return String(cString: buffer)
    }
}
