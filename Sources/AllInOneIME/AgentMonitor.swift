import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import UserNotifications

@MainActor
final class AgentMonitor: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AgentMonitor(host: AgentMonitorHost(), keeper: .shared, spots: .shared)

    private static let key = "agentWatch"
    private static let resultsKey = "agentResultsOnTheirWay"
    private static let putInKey = "agentResultsPutIn"
    private nonisolated static let goesBackKey = "agentGoesBack"
    private let host: AgentMonitorHost
    private let keeper: AgentReturnKeeper
    private let spots: AgentSpots?
    private var watch: AgentWatch
    private var onTheirWay = AgentWatch()
    private var putIn: [String]
    private var titles: [String: String] = [:]
    private var openSessions: [String: AgentSession] = [:]
    private var markForItsBox: [String: Int] = [:]
    private var timer: Timer?
    private var forgetting: Timer?
    private var polling = false
    private var isUnanswered = false
    static let interval: TimeInterval = 8
    private static let staysTrue: TimeInterval = 10
    private var waitingLooks = 0
    private var currentInterval: TimeInterval {
        guard !watch.isEmpty, watch.allWaiting else { return Self.interval }
        return waitingLooks < 5 ? 60 : 300
    }
    private var seen: [AgentSession]?
    private var listing: (sessions: [AgentSession], asked: Date)?
    private var replies = AgentReplyCache()
    static let listed = 9
    var hasRunningTask: Bool { Self.hasRunningTask(watch, now: Date()) || onTheirWay.tasks.contains { keeper.holds($0.id) } }

    init(host: AgentMonitorHost, keeper: AgentReturnKeeper, spots: AgentSpots? = nil) {
        (self.host, self.keeper, self.spots) = (host, keeper, spots)
        putIn = host.load(Self.putInKey).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
        watch = Self.saved(Self.key, in: host)
        let untold = Self.saved(Self.resultsKey, in: host).tasks
        watch.tasks = watch.tasks.filter { task in !untold.contains { $0.id == task.id } } + untold
        super.init()
        keeper.recall(putIn: putIn)
        keeper.settled = { [weak self] id, notPutIn in self?.settled(id, notPutIn: notPutIn) }
        keeper.asksIfTheLastWord = { [weak self] id in self?.asksIfTheLastWord(id) }
        keeper.overtaken = { [weak self] id in self?.forget(id) }
        store(watch, Self.key)
        store(onTheirWay, Self.resultsKey)
        forgetOldInTime()
    }

    private static func saved(_ key: String, in host: AgentMonitorHost) -> AgentWatch {
        host.load(key).flatMap { try? JSONDecoder().decode(AgentWatch.self, from: $0) } ?? AgentWatch()
    }

    static func hasRunningTask(_ watch: AgentWatch, now: Date) -> Bool {
        watch.tasks.contains { !$0.toldWaiting && isOfToday($0, now: now) }
    }

    private static func isOfToday(_ task: AgentWatch.Task, now: Date) -> Bool { now.timeIntervalSince(task.started) < 24 * 3600 }

    private var claude: String {
        get async { await Task.detached { ClaudeSessionMac.claudeURL?.path ?? "claude" }.value }
    }

    func setUp() {
        UNUserNotificationCenter.current().delegate = self
        if !watch.isEmpty { schedule() }
    }

    func start(_ prompt: String) async throws -> String {
        host.askToNotify()
        let output = try await AgentFolder.own.start(await claude, prompt)
        guard let id = ClaudeAgents.startedID(in: output) else {
            throw AgentError.notStarted(String(output.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300)))
        }
        watch.add(AgentWatch.Task(id: id, prompt: AgentPlace.question(in: prompt)))
        save()
        schedule()
        NotificationCenter.default.post(name: .allInOneIMEAgentStarted, object: self, userInfo: ["id": id])
        log.notice("background task \(id, privacy: .public) started")
        return id
    }

    func list() async throws -> [(session: AgentSession, reply: String?)] {
        lookOftenAgain()
        let asked = host.now()
        let output = try await Self.run(await claude, ClaudeAgents.listArguments)
        let all = await ClaudeAgents.currentSessions(from: output)
        let sessions = newest(keep(all, asked: asked).sessions)
        seen = sessions
        let known = replies.known
        let read = await Task.detached(priority: .userInitiated) { AgentReplyCache.readChanged(sessions, known: known) }.value
        replies.store(read)
        replies.keep(only: sessions)
        return listed(sessions)
    }

    var lastListed: [(session: AgentSession, reply: String?)]? { seen.map(listed) }

    private func listed(_ sessions: [AgentSession]) -> [(session: AgentSession, reply: String?)] {
        let known = replies.replies
        return sessions.map { ($0, known[$0.sessionId]) }
    }

    private func newest(_ sessions: [AgentSession]) -> [AgentSession] {
        AgentTaskList.newest(sessions, limit: Self.listed) { keeper.shown[$0] }
    }

    var looksNext: Date? { timer?.fireDate }

    var isWatching: Bool { looksNext != nil && currentInterval == Self.interval }

    func prompt(for id: String) -> String? { watch.tasks.first { $0.id == id }?.prompt }

    func open(_ id: String) {
        open(id, asksInTerminal: listing?.sessions.first { $0.shortID == id }?.progress.isAnsweredInTerminal == true)
    }

    func open(_ id: String, asksInTerminal: Bool) {
        guard asksInTerminal, let spots else { return goBack(to: id) }
        spots.goElsewhere { visit in
            let session = await self.listedAnew(id, by: ProcessInfo.processInfo.systemUptime + self.host.timeForResult)?.session
            guard !visit.isOver else { return }
            guard session?.progress.isAnsweredInTerminal ?? true else { return self.goBack(to: id) }
            await self.openInTerminal(id, on: visit, as: session)
        }
    }

    func follow(_ id: String, goesBack: Bool) {
        if goesBack { goBack(to: id) } else { openInTerminal(id) }
    }

    func goBack(to id: String) {
        guard let spots else { return openInTerminal(id) }
        let timeForResult = host.timeForResult
        spots.goBack(to: id, looking: { await self.look(at: id, by: $0 + timeForResult) }, otherwise: { await self.openInTerminal(id, on: $0) })
    }

    private func look(at id: String, by deadline: TimeInterval) async -> AgentSpots.Found {
        let nothing = AgentSpots.Found(goesOnInTerminal: false)
        while let (session, asked) = await current(id, by: deadline) {
            guard session.progress == .done else { return AgentSpots.Found(goesOnInTerminal: session.progress.isAnsweredInTerminal) }
            guard let reply = await session.lastReply() else { return AgentSpots.Found(goesOnInTerminal: keeper.shown[id] == nil) }
            guard !session.isCutShort, await !goesInItsBox(reply, of: session) else { return nothing }
            guard await session.isUnchanged(since: asked) else { continue }
            guard ProcessInfo.processInfo.systemUptime < deadline else { return nothing }
            let restored = [session.name ?? prompt(for: id) ?? "", reply].map { spots?.restore($0, of: id) ?? $0 }
            return AgentSpots.Found(result: AgentResult(title: restored[0], text: restored[1]), goesOnInTerminal: false)
        }
        return AgentSpots.Found()
    }

    private func goesInItsBox(_ reply: String, of session: AgentSession) async -> Bool {
        let id = session.shortID
        guard keeper.shown[id] != nil else { return false }
        guard let told = watch.tasks.first(where: { $0.id == id })?.toldTurn else { return markForItsBox[id].map { $0 == reply.hashValue } ?? true }
        return await session.hasGoneOn(after: told) != true && keeper.shown[id] != nil
    }

    private func current(_ id: String, by deadline: TimeInterval) async -> (session: AgentSession, asked: Date)? {
        let asked = host.now()
        if let listing, listing.asked <= asked, asked.timeIntervalSince(listing.asked) < Self.staysTrue,
           let session = listing.sessions.first(where: { $0.shortID == id && $0.progress == .done }),
           await session.isUnchanged(since: listing.asked) { return (session, listing.asked) }
        return await listedAnew(id, by: deadline)
    }

    private func keep(_ sessions: [AgentSession], asked: Date) -> (sessions: [AgentSession], asked: Date) {
        if let listing, listing.asked > asked, listing.asked <= host.now() { return listing }
        listing = (sessions, asked)
        return (sessions, asked)
    }

    private func listedAnew(_ id: String, by deadline: TimeInterval) async -> (session: AgentSession, asked: Date)? {
        let asked = host.now()
        let (program, left) = (await claude, deadline - ProcessInfo.processInfo.systemUptime)
        guard left > 0, let output = try? await Self.run(program, ClaudeAgents.listArguments, timeout: left) else { return nil }
        let sessions = await ClaudeAgents.currentSessions(from: output)
        let newest = keep(sessions, asked: asked)
        return newest.sessions.first { $0.shortID == id }.map { ($0, newest.asked) }
    }

    func openInTerminal(_ id: String) {
        guard let spots else {
            Task { await openInTerminal(id, on: nil) }
            return
        }
        spots.goElsewhere { await self.openInTerminal(id, on: $0) }
    }

    private func openInTerminal(_ id: String, on visit: AgentSpotVisit?, as known: AgentSession? = nil) async {
        lookOftenAgain()
        let program = await claude
        var session = known
        if session == nil {
            let sessions = (try? await Self.run(program, ClaudeAgents.listArguments)).map { ClaudeAgents.sessions(from: Data($0.utf8)) } ?? []
            session = sessions.first { $0.shortID == id || $0.sessionId.hasPrefix(id) }
        }
        let running = session?.pid.map { kill(pid_t($0), 0) == 0 } ?? true
        let (arguments, directory) = session.map { ClaudeAgents.openArguments($0, isRunning: running) } ?? (["attach", id], nil)
        do {
            guard try await host.openTerminal([program] + arguments, directory, { visit?.isOver == true }) else {
                return log.notice("background task \(id, privacy: .public): used meanwhile, Terminal isn't opened")
            }
            log.notice("background task \(id, privacy: .public) opened (\(running ? "attach" : "resume", privacy: .public))")
        } catch {
            log.error("could not open background task \(id, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    nonisolated static func openTerminal(_ command: [String], in directory: String?, unless isOver: @escaping @Sendable () -> Bool) async throws -> Bool {
        try await withCheckedThrowingContinuation { ended in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try TerminalLauncher.launch(command, name: "claude-open", directory: directory, unless: isOver) { ended.resume(returning: $0) }
                } catch {
                    ended.resume(throwing: error)
                }
            }
        }
    }

    private func schedule() {
        guard timer == nil, !watch.isEmpty else { return }
        timer = Timer.scheduledTimer(withTimeInterval: currentInterval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.timer = nil
                self?.poll()
            }
        }
    }

    private func lookOftenAgain() {
        guard waitingLooks > 0 else { return }
        waitingLooks = 0
        timer?.invalidate()
        timer = nil
        schedule()
    }

    func poll() {
        guard !polling, !watch.isEmpty else { return }
        polling = true
        timer?.invalidate()
        timer = nil
        Task {
            defer {
                self.polling = false
                self.waitingLooks = self.watch.allWaiting ? self.waitingLooks + 1 : 0
                self.schedule()
            }
            guard let sessions = await self.listedForWatch() else { return }
            self.seen = self.newest(sessions)
            NotificationCenter.default.post(name: .allInOneIMEAgentsPolled, object: self, userInfo: ["sessions": sessions])
            let events = self.watch.update(with: sessions)
            self.keepOnTheirWay(events)
            for case let .needsYou(task, session) in events {
                self.notify(id: task.id, title: tr("Claude 在等你：", "Claude needs you: ") + (session.name ?? task.prompt), goesBack: false,
                            body: tr("点这里在终端里继续", "Click to go on in Terminal"))
            }
            for case let .done(task, session) in events { await self.ended(task, session) }
            self.save()
        }
    }

    private func listedForWatch() async -> [AgentSession]? {
        while true {
            let asked = host.now()
            let output = try? await Self.run(await claude, ClaudeAgents.listArguments)
            isUnanswered = output == nil
            guard let output else { return nil }
            let sessions = await ClaudeAgents.currentSessions(from: output, watchedBy: watch)
            if keep(sessions, asked: asked).asked == asked { return sessions }
        }
    }

    private func asksIfTheLastWord(_ id: String) -> (@Sendable () -> Bool?)? {
        guard let session = openSessions[id], let turn = session.openTurn else { return nil }
        return { ClaudeAgents.hasGoneOn(session, after: turn).map { !$0 } }
    }

    private func keepOnTheirWay(_ events: [AgentWatch.Event]) {
        for case let .done(task, session) in events {
            if task.toldTurn != nil { letGo(task.id) }
            onTheirWay.tasks.removeAll { $0.id == task.id }
            onTheirWay.add(task)
            titles[task.id] = session.endedTitle(asked: task.prompt)
            openSessions[task.id] = session.openTurn == nil ? nil : session
        }
        save()
    }

    private func letGo(_ id: String) {
        keeper.letGo(id)
        save(putIn: putIn.filter { $0 != id })
    }

    private func ended(_ task: AgentWatch.Task, _ session: AgentSession) async {
        let title = session.endedTitle(asked: task.prompt)
        let reply = await session.lastReply()
        markForItsBox = markForItsBox.filter { keeper.shown[$0.key] != nil }
        markForItsBox[task.id] = reply?.hashValue
        switch await keeper.ended(task.id, reply: reply, succeeded: session.succeeded) {
        case .settled: break
        case .waiting:
            notify(id: task.id, title: title,
                   body: tr("点这里回到交代它的那个对话，输入框空着，结果就会自己放进去",
                            "Click to go to the chat you asked in; the result goes into its box once that is empty"))
        case .notKept:
            notify(id: task.id, title: title, goesBack: reply != nil, body: Self.beginning(of: reply), accepted: forgetsOnceTold(task.id))
            if !Self.isOfToday(task, now: host.now()) { forget(task.id) }
        }
    }

    private func settled(_ id: String, notPutIn reply: String?) {
        if reply == nil { remember(putIn: id) }
        guard let reply, let title = titles[id] else { return forget(id) }
        notify(id: id, title: title, body: Self.beginning(of: reply), accepted: forgetsOnceTold(id))
    }

    private func forgetsOnceTold(_ id: String) -> @MainActor () -> Void {
        let told = onTheirWay.tasks.first { $0.id == id }
        return { [weak self] in
            guard let self, self.onTheirWay.tasks.first(where: { $0.id == id }) == told else { return }
            self.forget(id)
        }
    }

    private func remember(putIn id: String) {
        guard !putIn.contains(id) else { return }
        save(putIn: (putIn.filter { $0 != id } + [id]).suffix(AgentTaskList.limit))
    }

    private func save(putIn ids: [String]) {
        putIn = ids
        if let data = try? JSONEncoder().encode(putIn) { host.store(data, Self.putInKey) }
    }

    private func forget(_ id: String) {
        (titles[id], openSessions[id]) = (nil, nil)
        guard onTheirWay.tasks.contains(where: { $0.id == id }) else { return }
        onTheirWay.tasks.removeAll { $0.id == id }
        save()
    }

    private func forgetOldInTime() {
        guard forgetting == nil, !onTheirWay.isEmpty || !watch.isEmpty else { return }
        forgetting = Timer.scheduledTimer(withTimeInterval: host.forgetsOldEvery, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.forgetting = nil
                self?.forgetOld()
            }
        }
    }

    private func forgetOld() {
        let now = host.now()
        for task in onTheirWay.tasks where !Self.isOfToday(task, now: now) && !keeper.holds(task.id) { forget(task.id) }
        if isUnanswered, watch.tasks.contains(where: { !Self.isOfToday($0, now: now) }) {
            watch.tasks.removeAll { !Self.isOfToday($0, now: now) }
            save()
        }
        forgetOldInTime()
    }

    private static func beginning(of reply: String?) -> String {
        reply.map { String($0.prefix(240)) } ?? tr("点这里查看", "Click to see it")
    }

    private func notify(id: String, title: String, goesBack: Bool = true, body: String, accepted: @escaping @MainActor () -> Void = {}) {
        let content = UNMutableNotificationContent()
        content.title = String(title.prefix(120))
        content.body = body
        content.sound = .default
        content.userInfo = ["agent": id, Self.goesBackKey: goesBack]
        host.notify(UNNotificationRequest(identifier: "agent-\(id)-\(Date().timeIntervalSince1970)", content: content, trigger: nil), accepted)
        log.notice("background task \(id, privacy: .public) reported")
    }

    private func save() {
        store(onTheirWay, Self.resultsKey)
        store(watch, Self.key)
        forgetOldInTime()
    }

    private func store(_ tasks: AgentWatch, _ key: String) {
        if let data = try? JSONEncoder().encode(tasks) { host.store(data, key) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let (id, result) = (info["agent"] as? String, info[ScriptTasks.resultKey] as? String)
        let goesBack = info[Self.goesBackKey] as? Bool == true
        let update = info[SystemUpdateNotices.userInfoKey] is String ? SystemUpdateNotices.action(response.actionIdentifier) : nil
        DispatchQueue.main.async {
            if let id { MainActor.assumeIsolated { AgentMonitor.shared.follow(id, goesBack: goesBack) } }
            if let result { MainActor.assumeIsolated { ScriptTasks.shared.openResult(file: result) } }
            if let update { MainActor.assumeIsolated { UpdateController.shared.respond(update) } }
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated static func run(_ executable: String, _ arguments: [String],
                                in directory: URL = FileManager.default.homeDirectoryForCurrentUser,
                                timeout: TimeInterval = 30) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                guard let url = CommandRunner.resolve(executable, path: ShellEnvironment.current["PATH"]) else {
                    continuation.resume(throwing: AgentError.failed(tr("找不到 claude 命令", "The claude command isn't installed")))
                    return
                }
                let result: ProcessOutput.Result
                do {
                    result = try ProcessOutput.run(url, arguments, environment: ShellEnvironment.current,
                                                   directory: directory, timeout: timeout)
                } catch {
                    continuation.resume(throwing: error)
                    return
                }
                let text = String(decoding: result.output, as: UTF8.self)
                guard result.status == 0 else {
                    let message = String(decoding: result.errors.isEmpty ? result.output : result.errors, as: UTF8.self)
                    continuation.resume(throwing: AgentError.failed(String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))))
                    return
                }
                continuation.resume(returning: text)
            }
        }
    }
}

extension Notification.Name {
    static let allInOneIMEConfigChanged = Notification.Name("AllInOneIMEConfigChanged")
    static let allInOneIMEShowSettingsPage = Notification.Name("AllInOneIMEShowSettingsPage")
    static let allInOneIMESettingsReopened = Notification.Name("AllInOneIMESettingsReopened")
    static let allInOneIMEAgentsPolled = Notification.Name("AllInOneIMEAgentsPolled")
    static let allInOneIMEAgentStarted = Notification.Name("AllInOneIMEAgentStarted")
    static let allInOneIMEAgentReturnsChanged = Notification.Name("AllInOneIMEAgentReturnsChanged")
    static let allInOneIMEAgentSpotsChanged = Notification.Name("AllInOneIMEAgentSpotsChanged")
}
