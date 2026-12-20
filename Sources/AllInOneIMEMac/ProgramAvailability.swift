import Foundation

@MainActor
public final class ProgramAvailability {
    private let readiness: ShellReadiness
    private var found: [String: Bool] = [:]
    private var given: [String: Bool] = [:]
    private var looking: Set<String> = []
    private var waiting = false
    private var forgotten = 0
    private let changed: @MainActor () -> Void

    public init(readiness: ShellReadiness = ShellEnvironment.readiness, changed: @escaping @MainActor () -> Void = {}) {
        self.readiness = readiness
        self.changed = changed
    }

    public func forget() {
        given.merge(found) { $1 }
        found = [:]
        looking = []
        forgotten += 1
    }

    public func pretend(_ program: String, installed: Bool) { found[program] = installed }

    public func installed(_ program: String, lookUp: () -> Bool) -> Bool {
        if let known = found[program] { return known }
        let ready = readiness.isReady
        let installed = lookUp()
        if ready { found[program] = installed } else { waitForTheShell() }
        return installed
    }

    @_disfavoredOverload
    public func installed(_ program: String, lookUpOffMain lookUp: @escaping @Sendable () -> Bool) -> Bool {
        if let known = found[program] { return known }
        let answer = given[program] ?? false
        guard !looking.contains(program) else { return answer }
        looking.insert(program)
        let (ready, forgotten) = (readiness.isReady, forgotten)
        DispatchQueue.global(qos: .userInitiated).async {
            let installed = lookUp()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.lookedUp(program, installed: installed, ready: ready, given: answer, forgotten: forgotten)
                }
            }
        }
        return answer
    }

    private func lookedUp(_ program: String, installed: Bool, ready: Bool, given answer: Bool, forgotten: Int) {
        guard forgotten == self.forgotten else { return }
        looking.remove(program)
        given[program] = installed
        if ready { found[program] = installed } else { waitForTheShell() }
        if installed != answer { changed() }
    }

    private func waitForTheShell() {
        guard !waiting else { return }
        waiting = true
        readiness.whenReady { [weak self] in
            guard let self else { return }
            waiting = false
            changed()
        }
    }
}
