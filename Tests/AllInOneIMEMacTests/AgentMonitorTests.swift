import Foundation
import Testing

@Suite(.serialized)
struct AgentMonitorTests {
    @Test func aTaskIsStartedOutsideTheHomeFolderAndToldAsItEnded() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-told")
        #expect(report["started"] == "aaaaaaa1,aaaaaaa2,aaaaaaa3,aaaaaaa4", "Claude Code refuses to start a task in the home folder: \(report)")
        #expect(report["told"] == "needs you,done,cut short,cut short",
                "a task that failed or was stopped is told as done, or a question waits for the results: \(report)")
        #expect(report["body"] == "It timed out.", "\(report)")
    }

    @Test func aTaskThatAnsweredWithAnEmojiAloneIsToldAsDone() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-emoji")
        #expect(report["listed"] == "done,working,working,working,done,working", "Claude Code calls it working for good: \(report)")
        #expect(report["told"] == "done,done" && report["bodies"] == "1\u{FE0F}\u{20E3},\u{1F44D}", "\(report)")
    }

    @Test func tasksThatEndTogetherAreAllKeptUntilTheirResultsAreIn() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-together")
        #expect(report["fewestSaved"] == "2", "quitting now loses a result: \(report)")
        #expect(report["holdsUpdatesOff"] == "true", "an update's restart takes the results from their boxes: \(report)")
        #expect(report["afterRestart"] == "2" && report["toldAfterRestart"] == "done,done", "\(report)")
        #expect(report["afterQuittingAnywhere"] == "2", "each of them once, wherever the saving was cut off: \(report)")
    }

    @Test func aResultWhoseNotificationIsNotAcceptedIsToldAfterARestart() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-untold")
        #expect(report["saved"] == "2" && report["told"] == "done,done", "forgotten before the notification was accepted: \(report)")
        #expect(report["toldAfterRestart"] == "done,done" && report["savedAfterRestart"] == "0", "\(report)")
    }

    @Test func aResultAwaitedWhileTheMacWasOffForADayIsToldOnceAtTheNextStart() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-off-for-a-day")
        #expect(report["told"] == "done,done", "its result is gone without a word: \(report)")
        #expect(report["saved"] == "aaaaaaa1", "with notifications off, old results would pile up: \(report)")
    }

    @Test func aResultTooLateForItsBoxWhoseNotificationIsNotAcceptedIsToldAfterARestart() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-late")
        #expect(report["heldBefore"] == "true" && report["heldAfter"] == "false", "premise, given up as it came in: \(report)")
        #expect(report["told"] == "done" && report["saved"] == "1", "forgotten before the notification was accepted: \(report)")
        #expect(report["toldAfterRestart"] == "done" && report["savedAfterRestart"] == "0", "\(report)")
    }

    @Test func whatWasAskedIsForgottenAfterADayWhenClaudeCodeNoLongerAnswers() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-unanswered")
        #expect(report["savedBeforeAsking"] == "1", "a task that ended while the Mac slept is never told: \(report)")
        #expect(report["savedUnanswered"] == "0" && report["timedOut"] == nil, "what was asked is kept with nobody to say how it ended: \(report)")
    }

    @Test func aResultStillAwaitedStaysListedHoweverManyNewerTasksThereAre() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-list")
        #expect(report["awaited"] == "9 with it", "what waits for the user is gone from the list: \(report)")
        #expect(report["putIn"] == "9 without it", "results long back in their boxes push newer tasks out: \(report)")
    }

    @Test func aResultPutInAsItComesInIsForgottenAtOnce() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-put")
        #expect(report["wrote"] == "It timed out." && report["told"] == "", "\(report)")
        #expect(report["saved"] == "0" && report["timedOut"] == nil, "what was asked is kept with its result in its box: \(report)")
        #expect(report["holdsUpdatesOff"] == "false", "\(report)")
    }

    @Test func aResultThatCouldNotBeToldIsForgottenAfterADayWithoutARestart() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-forgets")
        #expect(report["saved"] == "2" && report["savedSameDay"] == "2", "forgotten too early: \(report)")
        #expect(report["savedNextDay"] == "0" && report["timedOut"] == nil, "what was asked is kept with nothing to come: \(report)")
    }
}

enum AgentMonitorHarness {
    static let swift = #"""


    @MainActor
    enum AgentMonitorRound {
        static let home = FileManager.default.homeDirectoryForCurrentUser
        static var saved: [String: Data] = [:]
        static var countsSaved = false
        static var fewestSaved = Int.max
        static var accepts = true
        static var now = Date()
        static var moments: [[String: Data]] = []
        static var told: [UNNotificationContent] = []
        static let host = AgentMonitorHost(load: { saved[$0] }, store: { data, key in
            saved[key] = data
            guard countsSaved else { return }
            fewestSaved = min(fewestSaved, savedTasks.count)
            moments.append(saved)
        }, askToNotify: {}, notify: { request, accepted in
            told.append(request.content)
            if accepts { accepted() }
        }, now: { now }, forgetsOldEvery: 0.05)

        static var savedTasks: Set<String> {
            Set(saved.values.flatMap { (try? JSONDecoder().decode(AgentWatch.self, from: $0))?.tasks.map(\.id) ?? [] })
        }

        static var titles: String {
            told.map { content in
                if content.title.hasPrefix(tr("Claude 完成了：", "Claude is done: ")) { return "done" }
                if content.title.hasPrefix(tr("Claude 在等你：", "Claude needs you: ")) { return "needs you" }
                return content.title.hasPrefix(tr("Claude 没做完：", "Claude didn't finish: ")) ? "cut short" : content.title
            }.joined(separator: ",")
        }

        static func run(_ way: String) {
            guard installClaude() else { return AgentReturnRound.say("claude", "none") }
            switch way {
            case "agent-monitor-told": toldAsEnded()
            case "agent-monitor-untold": untold()
            case "agent-monitor-emoji": answeredWithAnEmoji()
            case "agent-monitor-forgets": forgetsOld()
            case "agent-monitor-late": tooLateForItsBox()
            case "agent-monitor-put": putInAtOnce()
            case "agent-monitor-list": listed()
            case "agent-monitor-unanswered": unanswered()
            case "agent-monitor-off-for-a-day": offForADay()
            default: endedTogether()
            }
        }

        static func installClaude() -> Bool {
            install("""
                #!/bin/sh
                if [ "$1" = agents ]; then cat "$HOME/sessions.json"; exit 0; fi
                if [ "$(basename "$(pwd)")" = "$(basename "$HOME")" ]; then
                    echo "Workspace not trusted. Start this from a project directory." >&2; exit 1
                fi
                for last; do :; done
                echo "backgrounded · $last"
                """)
        }

        static func install(_ script: String) -> Bool {
            let folder = home.appendingPathComponent(".local/bin", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return FileManager.default.createFile(atPath: folder.appendingPathComponent("claude").path, contents: Data(script.utf8),
                                                  attributes: [.posixPermissions: 0o700])
        }

        static func end(_ states: [(id: String, state: String)]) {
            let transcripts = ClaudeAgents.projectsRoot.appendingPathComponent("agent", isDirectory: true)
            try? FileManager.default.createDirectory(at: transcripts, withIntermediateDirectories: true)
            let reply = #"{"type":"assistant","message":{"content":[{"type":"text","text":"It timed out."}]}}"#
            for (id, _) in states { try? Data(reply.utf8).write(to: transcripts.appendingPathComponent(id + ".jsonl")) }
            let sessions = states.map { AgentSession(id: $0.id, sessionId: $0.id, state: $0.state) }
            try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
        }

        static func start(_ ids: [String], with monitor: AgentMonitor) {
            AgentReturnRound.wait {
                var started: [String] = []
                for id in ids { started.append((try? await monitor.start(id)) ?? "failed") }
                AgentReturnRound.say("started", started.joined(separator: ","))
            }
        }

        static func poll(_ monitor: AgentMonitor, untilTold count: Int) {
            monitor.poll()
            AgentReturnRound.wait { while told.count < count { try? await Task.sleep(for: .milliseconds(20)) } }
        }

        static func toldAsEnded() {
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            start(["aaaaaaa1", "aaaaaaa2", "aaaaaaa3", "aaaaaaa4"], with: monitor)
            end([("aaaaaaa1", "done"), ("aaaaaaa2", "failed"), ("aaaaaaa3", "stopped"), ("aaaaaaa4", "blocked")])
            poll(monitor, untilTold: 4)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("body", told.dropFirst().first?.body ?? "none")
        }

        static func answeredWithAnEmoji() {
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            let tasks = [("aaaaaaa1", "\u{1F44D}", "end_turn", "idle"), ("aaaaaaa2", "Done.", "end_turn", "idle"),
                         ("aaaaaaa3", "\u{1F44D}", "end_turn", "busy"), ("aaaaaaa4", "\u{1F44D}", "tool_use", "idle"),
                         ("aaaaaaa5", "1\u{FE0F}\u{20E3}", "end_turn", "idle"), ("aaaaaaa6", "\u{1F44D}", "end_turn", "idle")]
            start(tasks.map { $0.0 }, with: monitor)
            end(tasks.map { ($0.0, "working") })
            let transcripts = ClaudeAgents.projectsRoot.appendingPathComponent("agent", isDirectory: true)
            for (id, reply, stop, _) in tasks {
                let answer = #"{"type":"assistant","message":{"stop_reason":""# + stop + #"","content":[{"type":"text","text":""# + reply + #""}]}}"#
                let last = id == "aaaaaaa6" ? #"{"type":"user","mess"# : #"{"type":"system","subtype":"turn_duration"}"#
                let lines = [#"{"type":"user","message":{"content":"Say yes"}}"#, answer, last]
                try? Data(lines.joined(separator: "\n").utf8).write(to: transcripts.appendingPathComponent(id + ".jsonl"))
            }
            let sessions = tasks.map { AgentSession(id: $0.0, sessionId: $0.0, status: $0.3, state: "working") }
            try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
            AgentReturnRound.wait {
                let listed = ((try? await monitor.list()) ?? []).sorted { $0.session.shortID < $1.session.shortID }
                AgentReturnRound.say("listed", listed.map { $0.session.progress == .done ? "done" : "working" }.joined(separator: ","))
            }
            poll(monitor, untilTold: 2)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("bodies", told.map(\.body).sorted().joined(separator: ","))
        }

        static func untold() {
            let ids = ["aaaaaaa1", "aaaaaaa2"]
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            start(ids, with: monitor)
            end(ids.map { ($0, "done") })
            accepts = false
            poll(monitor, untilTold: 2)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("saved", savedTasks.count)
            (told, accepts) = ([], true)
            poll(AgentMonitor(host: host, keeper: AgentReturnKeeper()), untilTold: 2)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            AgentReturnRound.say("toldAfterRestart", titles)
            AgentReturnRound.say("savedAfterRestart", savedTasks.count)
        }

        static func forgetsOld() {
            let ids = ["aaaaaaa1", "aaaaaaa2"]
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            start(ids, with: monitor)
            end(ids.map { ($0, "done") })
            accepts = false
            poll(monitor, untilTold: 2)
            AgentReturnRound.say("saved", savedTasks.count)
            now = Date().addingTimeInterval(23 * 3600)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            AgentReturnRound.say("savedSameDay", savedTasks.count)
            now = Date().addingTimeInterval(25 * 3600)
            AgentReturnRound.wait { while !savedTasks.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            AgentReturnRound.say("savedNextDay", savedTasks.count)
            withExtendedLifetime(monitor) {}
        }

        static func asked(_ id: String, with keeper: AgentReturnKeeper) -> AgentMonitor? {
            let round = AgentReturnRound.self
            guard let place = AgentPlace(app: round.slack, place: round.ann, pane: .chat("D024BE91L", in: "T024BE7LD")) else { return nil }
            keeper.interval = 60
            keeper.readers.secureInput = { false }
            let monitor = AgentMonitor(host: host, keeper: keeper)
            start([id], with: monitor)
            keeper.began(id, at: place, in: FieldIdentity(element: "A" as CFString))
            round.wait { await keeper.look() }
            end([(id, "done")])
            return monitor
        }

        static func tooLateForItsBox() {
            let (id, keeper) = ("aaaaaaa1", AgentReturnKeeper())
            keeper.readers.frontmost = { "com.apple.Safari" }
            keeper.readers.read = { _, _, _ in nil }
            guard let monitor = asked(id, with: keeper) else { return AgentReturnRound.say("place", "none") }
            AgentReturnRound.say("heldBefore", keeper.holds(id))
            keeper.readers.now = { Date().addingTimeInterval(25 * 3600) }
            accepts = false
            poll(monitor, untilTold: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            AgentReturnRound.say("heldAfter", keeper.holds(id))
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("saved", savedTasks.count)
            (told, accepts) = ([], true)
            poll(AgentMonitor(host: host, keeper: AgentReturnKeeper()), untilTold: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            AgentReturnRound.say("toldAfterRestart", titles)
            AgentReturnRound.say("savedAfterRestart", savedTasks.count)
        }

        static func listed() {
            let (keeper, box) = keeperOfOneBox()
            guard let monitor = asked("aaaaaaa1", with: keeper) else { return AgentReturnRound.say("place", "none") }
            let newer = (1...12).map { AgentSession(id: "newer\($0)", sessionId: "newer\($0)", state: "done", startedAt: 1000 + Double($0)) }
            let sessions = newer + [AgentSession(id: "aaaaaaa1", sessionId: "aaaaaaa1", state: "done", startedAt: 1000)]
            try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
            func say(_ key: String) {
                AgentReturnRound.wait {
                    let ids = ((try? await monitor.list()) ?? []).map(\.session.shortID)
                    AgentReturnRound.say(key, "\(ids.count) \(ids.contains("aaaaaaa1") ? "with it" : "without it")")
                }
            }
            say("awaited")
            AgentReturnRound.wait { _ = await keeper.ended("aaaaaaa1", reply: "It timed out.", succeeded: true) }
            AgentReturnRound.say("wrote", box.text("A"))
            say("putIn")
        }

        static func putInAtOnce() {
            let (keeper, box) = keeperOfOneBox()
            guard let monitor = asked("aaaaaaa1", with: keeper) else { return AgentReturnRound.say("place", "none") }
            monitor.poll()
            AgentReturnRound.wait { while !savedTasks.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            AgentReturnRound.say("wrote", box.text("A"))
            AgentReturnRound.say("holdsUpdatesOff", monitor.hasRunningTask)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("saved", savedTasks.count)
        }

        static func keeperOfOneBox() -> (AgentReturnKeeper, AgentBoxes) {
            let (keeper, box, slack) = (AgentReturnKeeper(), AgentBoxes(), AgentReturnRound.slack)
            box.set("A", AgentReturnRound.ann)
            box.focus("A")
            keeper.boxes = AgentBoxesSeen(settling: 0)
            keeper.readers = AgentFieldReaders(focused: { _ in box.focused }, read: { box.read($0, app: $1, inFront: $2) },
                                               text: { box.lastText($0) }, write: { box.write($0, $1) },
                                               end: { $1 }, moveCaret: { box.moveCaret($0, to: $1) }, frontmost: { slack }, composing: { false },
                                               usedWithin: { _ in false }, pressedWithin: { _ in false }, filled: {})
            return (keeper, box)
        }

        static func unanswered() {
            start(["aaaaaaa1"], with: AgentMonitor(host: host, keeper: AgentReturnKeeper()))
            guard install("#!/bin/sh\nexit 1\n") else { return AgentReturnRound.say("claude", "none") }
            now = Date().addingTimeInterval(25 * 3600)
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            AgentReturnRound.say("savedBeforeAsking", savedTasks.count)
            monitor.poll()
            AgentReturnRound.wait { while !savedTasks.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            AgentReturnRound.say("savedUnanswered", savedTasks.count)
            withExtendedLifetime(monitor) {}
        }

        static func offForADay() {
            var (awaited, seldom) = (AgentWatch(), host)
            for (id, hours) in [("aaaaaaa1", 23.0), ("aaaaaaa2", 25.0)] {
                awaited.add(AgentWatch.Task(id: id, prompt: "ask", started: Date().addingTimeInterval(-hours * 3600)))
            }
            saved["agentResultsOnTheirWay"] = try? JSONEncoder().encode(awaited)
            end(awaited.tasks.map { ($0.id, "done") })
            (accepts, seldom.forgetsOldEvery) = (false, 3600)
            poll(AgentMonitor(host: seldom, keeper: AgentReturnKeeper()), untilTold: 2)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("saved", savedTasks.sorted().joined(separator: ","))
        }

        static func endedTogether() {
            let round = AgentReturnRound.self
            guard let place = AgentPlace(app: round.slack, place: round.ann, pane: .chat("D024BE91L", in: "T024BE7LD")) else { return round.say("place", "none") }
            let keeper = AgentReturnKeeper()
            keeper.readers.frontmost = { "com.apple.Safari" }
            keeper.readers.read = { _, _, _ in nil }
            keeper.readers.secureInput = { false }
            let monitor = AgentMonitor(host: host, keeper: keeper)
            let ids = ["aaaaaaa1", "aaaaaaa2"]
            start(ids, with: monitor)
            for id in ids { keeper.began(id, at: place, in: FieldIdentity(element: id as CFString)) }
            end(ids.map { ($0, "done") })
            countsSaved = true
            poll(monitor, untilTold: 2)
            round.say("holdsUpdatesOff", monitor.hasRunningTask)
            told = []
            let restarted = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            countsSaved = false
            round.say("fewestSaved", fewestSaved)
            round.say("afterRestart", ids.filter { restarted.prompt(for: $0) != nil }.count)
            poll(restarted, untilTold: 2)
            round.say("toldAfterRestart", titles)
            round.say("afterQuittingAnywhere", Set(moments.map(watchedAfterQuitting)).map(String.init).joined(separator: ","))
        }

        static func watchedAfterQuitting(_ moment: [String: Data]) -> Int {
            saved = moment
            _ = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            return saved["agentWatch"].flatMap { try? JSONDecoder().decode(AgentWatch.self, from: $0) }?.tasks.count ?? 0
        }
    }
    """#
}
