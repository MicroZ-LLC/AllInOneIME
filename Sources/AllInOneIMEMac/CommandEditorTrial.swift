import AllInOneIMECore
import Foundation
import Observation

@MainActor @Observable
public final class CommandEditorTrial {
    public enum Outcome: Equatable, Sendable {
        case running
        case passed(String)
        case failed(String)
    }

    public var sample: String {
        get { typed }
        set {
            guard newValue != typed else { return }
            typed = newValue
            stop()
        }
    }

    public private(set) var outcome: Outcome?
    private var typed: String
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var runs = 0

    public init(sample: String = "", outcome: Outcome? = nil) {
        typed = sample
        self.outcome = outcome
    }

    public func start(_ command: CustomCommand, ask: @escaping CommandTrial.Asker) {
        stop()
        runs += 1
        let (run, sample) = (runs, typed)
        outcome = .running
        task = Task {
            let outcome: Outcome
            do {
                outcome = .passed(try await CommandTrial.run(command, sample: sample, ask: ask))
            } catch {
                outcome = .failed(UIText.describe(error))
            }
            guard !Task.isCancelled, run == runs else { return }
            self.outcome = outcome
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        outcome = nil
    }
}
