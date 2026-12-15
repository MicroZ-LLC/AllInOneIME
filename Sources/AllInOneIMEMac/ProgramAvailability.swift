import Foundation

/// Whether programs are on this Mac, for the main thread (the input method's `AgentAvailability`: `@agent`'s settings,
/// the `@question` hand-off), each looked up on the login shell's PATH (`ShellEnvironment.path`) and kept until
/// `forget`. The main thread never waits for the shell: until it has answered (`ShellReadiness`), a program is looked up
/// each time it's asked about (on the fallback PATH) and nothing is kept; once it has, `changed` is told on the main
/// thread, so what showed such an answer asks again.
@MainActor
public final class ProgramAvailability {
    private let readiness: ShellReadiness
    private var found: [String: Bool] = [:]
    /// Answers given while a program is looked up again (`installed(_:lookUpOffMain:)`): one found before the shell
    /// answered, or before `forget`.
    private var given: [String: Bool] = [:]
    /// The programs being looked up off the main thread.
    private var looking: Set<String> = []
    /// Whether `changed` waits for the shell to answer.
    private var waiting = false
    /// How many times it was told to `forget`: a lookup started before the last one answers what may have changed since.
    private var forgotten = 0
    /// What showed an answer given before the shell answered asks again.
    private let changed: @MainActor () -> Void

    public init(readiness: ShellReadiness = ShellEnvironment.readiness, changed: @escaping @MainActor () -> Void = {}) {
        self.readiness = readiness
        self.changed = changed
    }

    /// Looked up again from now on: off the main thread (`installed(_:lookUpOffMain:)`), the answers known given meanwhile.
    /// A lookup under way started before this: its answer is never kept, and the next ask starts one anew.
    public func forget() {
        given.merge(found) { $1 }
        found = [:]
        looking = []
        forgotten += 1
    }

    /// `program` taken as installed or not, until `forget` (the self-test's).
    public func pretend(_ program: String, installed: Bool) { found[program] = installed }

    /// Whether `program` is installed: as found before, else as `lookUp` finds it now (on `ShellEnvironment.path`), kept
    /// once the shell has answered.
    public func installed(_ program: String, lookUp: () -> Bool) -> Bool {
        if let known = found[program] { return known }
        // Asked before the lookup: one made on the fallback PATH is never kept.
        let ready = readiness.isReady
        let installed = lookUp()
        if ready { found[program] = installed } else { waitForTheShell() }
        return installed
    }

    /// Whether `program` is installed, at once: as found before (not installed where it never was looked up), while
    /// `lookUp` looks it up off the main thread (the PATH's folders, LaunchServices, a folder maybe on a network volume),
    /// one lookup per program at a time. An answer other than the one given is told (`changed`) and given from then on;
    /// kept once the shell has answered (`ShellReadiness`), else looked up again at the next ask. (Named in the call: a
    /// trailing closure is `installed(_:lookUp:)`'s.)
    @_disfavoredOverload
    public func installed(_ program: String, lookUpOffMain lookUp: @escaping @Sendable () -> Bool) -> Bool {
        if let known = found[program] { return known }
        let answer = given[program] ?? false
        guard !looking.contains(program) else { return answer }
        looking.insert(program)
        // Asked before the lookup: one made on the fallback PATH is never kept.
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

    /// `program`'s lookup off the main thread answered `installed`; not taken where `forget` was told since it started.
    private func lookedUp(_ program: String, installed: Bool, ready: Bool, given answer: Bool, forgotten: Int) {
        guard forgotten == self.forgotten else { return }
        looking.remove(program)
        given[program] = installed
        if ready { found[program] = installed } else { waitForTheShell() }
        if installed != answer { changed() }
    }

    /// `changed` told once the shell has answered: what showed an answer found before asks again.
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
