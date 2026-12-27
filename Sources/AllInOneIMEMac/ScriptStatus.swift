import AllInOneIMECore
import Foundation

@MainActor
public final class ScriptStatus {
    public static let shared = ScriptStatus()

    private var schedule = StatusSchedule()
    private var prepared = false
    private let read: @Sendable () -> [String: StatusSchedule.Kept]
    private static let writes = DispatchQueue(label: "com.allinoneime.inputmethod.script-statuses", qos: .utility)

    init(read: @escaping @Sendable () -> [String: StatusSchedule.Kept] = { StatusFile.shared.read() }) {
        self.read = read
    }

    public func prepare(done: (@MainActor () -> Void)? = nil) {
        let read = self.read
        Self.writes.async {
            let kept = read()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.schedule.adopt(kept)
                    self.prepared = true
                    done?()
                }
            }
        }
    }

    public func text(for command: ScriptCommand) -> String? { schedule.text(for: command.id) }

    func text(forID id: String) -> String? { schedule.text(for: id) }

    public func refresh(
        _ commands: [ScriptCommand], environment: @escaping (ScriptCommand) async -> [String: String]?,
        ended: @escaping () -> Void
    ) {
        for command in schedule.due(commands) {
            Task { @MainActor [weak self] in
                var line: String?
                if let env = await environment(command) {
                    do {
                        for try await update in CommandRunner.run(command, arguments: [], environment: env, status: true)
                        where update.isFinal {
                            line = update.output.lines.first.map { String($0.prefix(40)) }
                        }
                    } catch {
                        line = nil
                    }
                }
                if self?.schedule.finished(command.id, line: line) == true, self?.prepared == true, let kept = self?.schedule.kept {
                    Self.writes.async { StatusFile.shared.write(kept) }
                }
                ended()
            }
        }
    }
}
