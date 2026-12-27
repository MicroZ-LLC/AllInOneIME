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

        var resultFile: String { "\(command.name)-\(Int(started.timeIntervalSince1970))-\(id).txt" }
        var resultText: String {
            let text = output?.copyText ?? ""
            guard case let .failed(message) = outcome else { return text }
            return text.isEmpty ? message : text + "\n\n" + message
        }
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
    static let resultKey = "scriptResult"
    static let resultsKept: TimeInterval = 7 * 24 * 3600

    var askToNotify: () -> Void = {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    var notify: (_ run: Run, _ title: String, _ body: String) -> Void = { run, title, body in
        let content = UNMutableNotificationContent()
        content.title = String(title.prefix(120))
        content.body = String(body.prefix(240))
        content.sound = .default
        content.userInfo = [resultKey: run.resultFile]
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: "script-\(run.id)-\(Date().timeIntervalSince1970)",
                content: content, trigger: nil))
    }

    var resultsFolder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "AllInOneIME").appendingPathComponent("ScriptResults")
    var open: (URL) -> Void = { NSWorkspace.shared.openWithoutWaiting($0) }

    var background: [Run] { runs.filter(\.detached).reversed() }

    func showSamples(_ samples: [Run]) { runs = samples }

    func start(
        _ command: ScriptCommand, arguments: [String], environment: [String: String], detached: Bool,
        handler: ((Event) -> Void)?
    ) -> Int? {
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

    func startInBackground(
        _ command: ScriptCommand, arguments: [String],
        prepare: @escaping @Sendable () async -> Result<[String: String], DescribedError>,
        say: @escaping (String) -> Void
    ) {
        let token = UUID()
        preparing[token] = Task { @MainActor [weak self] in
            let prepared = await prepare()
            guard let self else { return }
            self.preparing[token] = nil
            switch prepared {
            case let .failure(error): say(error.message)
            case let .success(environment):
                if self.start(command, arguments: arguments, environment: environment, detached: true, handler: nil) == nil {
                    say(
                        tr(
                            "\(command.title) 已经在后台运行了（或后台命令太多）",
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
            notify(
                run, tr("完成了：", "Done: ", key: "task.done") + title,
                run.output?.notificationBody ?? tr("点这里查看输出", "Click to see what it printed"))
        case let .failed(message):
            notify(run, tr("出错了：", "Failed: ") + title, message)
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
        let file = resultsFolder.appendingPathComponent(run.resultFile)
        if Self.write(run.resultText, to: file) { open(file) }
    }

    func openResult(file name: String) {
        if let run = runs.first(where: { $0.resultFile == name }) { return openResult(run.id) }
        let file = resultsFolder.appendingPathComponent((name as NSString).lastPathComponent)
        if file.pathExtension == "txt", FileManager.default.fileExists(atPath: file.path) { open(file) }
    }

    func keepResults(now: Date = Date()) -> @Sendable () -> Void {
        let (folder, oldest) = (resultsFolder, now.addingTimeInterval(-Self.resultsKept))
        let results = runs.filter { $0.detached && $0.outcome != .running }.map { ($0.resultFile, $0.resultText) }
        return {
            Self.removeResults(in: folder, before: oldest)
            for (name, text) in results { _ = Self.write(text, to: folder.appendingPathComponent(name)) }
        }
    }

    nonisolated private static func removeResults(in folder: URL, before oldest: Date) {
        let key = URLResourceKey.contentModificationDateKey
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [key])) ?? [] {
            guard let modified = (try? file.resourceValues(forKeys: [key]))?.contentModificationDate, modified < oldest else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    nonisolated private static func write(_ text: String, to file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            return true
        } catch {
            log.error("could not write an extension's result: \(String(describing: error), privacy: .public)")
            return false
        }
    }
}

extension Notification.Name {
    static let allInOneIMEScriptRunsChanged = Notification.Name("AllInOneIMEScriptRunsChanged")
}
