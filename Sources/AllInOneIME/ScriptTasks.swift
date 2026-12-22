import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import UserNotifications

@MainActor
final class ScriptTasks {
    static let shared = ScriptTasks()

    struct Run: Identifiable, Equatable {
        enum Outcome: Equatable {
            case running
            case done
            case failed(String)
        }

        let id: Int
        let command: ScriptCommand
        let started: Date
        var finished: Date?
        var outcome: Outcome = .running
        var output: ScriptOutput?
        var detached: Bool
    }

    enum Event {
        case update(CommandRunner.ScriptUpdate)
        case failed(Error)
    }

    private(set) var runs: [Run] = []
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var handlers: [Int: (Event) -> Void] = [:]
    private var counter = 0
    static let keptFinished = 8

    var askToNotify: () -> Void = {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    var notify: (_ id: Int, _ title: String, _ body: String) -> Void = { id, title, body in
        let content = UNMutableNotificationContent()
        content.title = String(title.prefix(120))
        content.body = String(body.prefix(240))
        content.sound = .default
        content.userInfo = ["scriptRun": id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "script-\(id)-\(Date().timeIntervalSince1970)",
                                                                     content: content, trigger: nil))
    }

    var background: [Run] { runs.filter(\.detached).reversed() }

    func showSamples(_ samples: [Run]) { runs = samples }

    func start(_ command: ScriptCommand, arguments: [String], environment: [String: String], detached: Bool,
               handler: ((Event) -> Void)?) -> Int? {
        if detached {
            guard BackgroundRuns.admits(command.id, running: runningInBackground) else { return nil }
            askToNotify()
        } else {
            for run in runs where !run.detached && run.command.id == command.id && run.outcome == .running { cancel(run.id) }
        }
        counter += 1
        let id = counter
        runs.append(Run(id: id, command: command, started: Date(), detached: detached))
        if let handler { handlers[id] = handler }
        let stream = CommandRunner.run(command, arguments: arguments, environment: environment)
        tasks[id] = Task { @MainActor [weak self] in
            do {
                for try await update in stream {
                    guard let self, !Task.isCancelled else { return }
                    self.update(id) { $0.output = update.output }
                    self.handlers[id]?(.update(update))
                    if update.isFinal { self.finish(id, .done) }
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.handlers[id]?(.failed(error))
                self.finish(id, .failed(UIText.describe(error)))
            }
        }
        log.notice("extension \(detached ? "started in the background" : "started", privacy: .public) (run \(id))")
        changed()
        return id
    }

    private var preparing: [UUID: Task<Void, Never>] = [:]

    func startInBackground(_ command: ScriptCommand, arguments: [String],
                           prepare: @escaping @Sendable () async -> Result<[String: String], DescribedError>,
                           say: @escaping (String) -> Void) {
        let token = UUID()
        preparing[token] = Task { @MainActor [weak self] in
            let prepared = await prepare()
            guard let self else { return }
            self.preparing[token] = nil
            switch prepared {
            case let .failure(error): say(error.message)
            case let .success(environment):
                if self.start(command, arguments: arguments, environment: environment, detached: true, handler: nil) == nil {
                    say(tr("\(command.title) 已经在后台运行了（或后台命令太多）",
                           "\(command.title) is already running in the background (or too many are)"))
                }
            }
        }
    }

    func cancel(_ id: Int) {
        tasks[id]?.cancel()
        tasks[id] = nil
        handlers[id] = nil
        if let index = runs.firstIndex(where: { $0.id == id }), runs[index].outcome == .running {
            if runs[index].detached { runs[index].outcome = .failed(tr("已停止", "Stopped")) } else { runs.remove(at: index) }
        }
        changed()
    }

    private var runningInBackground: [String] {
        runs.filter { $0.detached && $0.outcome == .running }.map(\.command.id)
    }

    func detach(_ id: Int) {
        guard let index = runs.firstIndex(where: { $0.id == id }), runs[index].outcome == .running else { return }
        guard BackgroundRuns.admits(runs[index].command.id, running: runningInBackground) else {
            log.notice("extension run \(id) stopped: no room in the background")
            cancel(id)
            return
        }
        handlers[id] = nil
        runs[index].detached = true
        askToNotify()
        log.notice("extension run \(id) goes on in the background")
        changed()
    }

    func remove(_ id: Int) {
        cancel(id)
        runs.removeAll { $0.id == id }
        changed()
    }

    private func update(_ id: Int, _ change: (inout Run) -> Void) {
        guard let index = runs.firstIndex(where: { $0.id == id }) else { return }
        change(&runs[index])
    }

    private func finish(_ id: Int, _ outcome: Run.Outcome) {
        tasks[id] = nil
        handlers[id] = nil
        guard let index = runs.firstIndex(where: { $0.id == id }) else { return }
        runs[index].outcome = outcome
        runs[index].finished = Date()
        let run = runs[index]
        guard run.detached else {
            runs.remove(at: index)
            return
        }
        let title = run.command.title
        switch outcome {
        case .done:
            notify(id, tr("完成了：", "Done: ", key: "task.done") + title,
                   run.output?.notificationBody ?? tr("点这里查看输出", "Click to see what it printed"))
        case let .failed(message):
            notify(id, tr("出错了：", "Failed: ") + title, message)
        case .running: break
        }
        log.notice("extension run \(id) finished in the background")
        let finished = runs.filter { $0.detached && $0.outcome != .running }
        if finished.count > Self.keptFinished, let oldest = finished.first { runs.removeAll { $0.id == oldest.id } }
        changed()
    }

    private func changed() {
        NotificationCenter.default.post(name: .allInOneIMEScriptRunsChanged, object: self)
    }

    func openResult(_ id: Int) {
        guard let run = runs.first(where: { $0.id == id }) else { return }
        var text = run.output?.copyText ?? ""
        if case let .failed(message) = run.outcome { text += (text.isEmpty ? "" : "\n\n") + message }
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "AllInOneIME").appendingPathComponent("ScriptResults")
        let name = run.command.name + "-" + String(id) + ".txt"
        let file = folder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            NSWorkspace.shared.openWithoutWaiting(file)
        } catch {
            log.error("could not write an extension's result: \(String(describing: error), privacy: .public)")
        }
    }
}

extension Notification.Name {
    static let allInOneIMEScriptRunsChanged = Notification.Name("AllInOneIMEScriptRunsChanged")
}
