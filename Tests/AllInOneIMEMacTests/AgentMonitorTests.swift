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
        #expect(report["leadBack"] == "false,true,true,false", "a click on one that ended without a word leads to nothing to read: \(report)")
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
        #expect(report["leadToChat"] == "true,true", "a click on \u{201C}it waits for its box\u{201D} opens Terminal: \(report)")
        #expect(report["leadToChatAfterRestart"] == "true,true", "a click on the result itself opens Terminal: \(report)")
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
        #expect(report["amongOldPrompts"] == "9 with it", "prompts nobody answered for days push newer tasks out: \(report)")
    }

    @Test func aResultPutInAsItComesInIsForgottenAtOnce() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-put")
        #expect(report["wrote"] == "It timed out." && report["told"] == "", "\(report)")
        #expect(report["saved"] == "0" && report["timedOut"] == nil, "what was asked is kept with its result in its box: \(report)")
        #expect(report["holdsUpdatesOff"] == "false", "\(report)")
        #expect(report["listedAfterRestart"] == "putIn", "after an update it is listed with the tasks that never come back: \(report)")
        #expect(report["backAtItsBox"] == "closed" && report["repliedSince"] == "closed com.apple.Notes : See you on Friday.",
                "what Claude replied since is nowhere to be read, or what is in the box shows too: \(report)")
    }

    @Test func aTaskGoesBackToWhereItWasAskedAlsoAfterARestart() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-goes-back")
        let slack = "com.tinyspeck.slackmacgap opens slack://channel?team=T024BE7LD&id=D024BE91L"
        #expect(report["opened"] == "\(slack) field. com.apple.Notes window field. terminal. com.example.gone terminal. com.tinyspeck.slackmacgap window field. terminal.",
                "Terminal is for a question of Claude's, an app that is gone and a place nobody knows; a chat still shown isn't opened anew: \(report)")
        #expect(report["answeredSince"] == "com.apple.Notes window field.", "the panel knows it was answered, what was last polled doesn't: \(report)")
        #expect(report["toldItIsDone"] == "com.apple.Notes window field." && report["toldItWaits"] == "terminal.",
                "a notification leads where it said, whatever was last polled: \(report)")
        #expect(report["stopsSince"] == "com.apple.Notes window field. terminal.", "a prompt that came after the list isn't led to: \(report)")
        #expect(report["goesOnSince"] == "com.apple.Notes window field.", "Terminal opens for a prompt that is answered by now: \(report)")
        #expect(report["asksInThePanel"] == "terminal.", "a prompt only the panel knows of leads to its app first: \(report)")
        for wordless in ["endedWithoutAWord", "failedWithoutAWord"] {
            #expect(report[wordless] == "com.apple.Notes window field. terminal.", "there is nothing to read where it leads (\(wordless)): \(report)")
        }
        #expect(report["inItsBoxAndCleanedUp"] == "com.apple.Notes window field.", "Terminal opens for a reply that is in its box: \(report)")
        #expect(report["afterRestart"] == "\(slack) app. com.apple.Notes app.", "\(report)")
        #expect(report["afterDamage"] == "aaaaaaa2,aaaaaaa3,aaaaaaa4,aaaaaaa5", "one unreadable task takes the others with it: \(report)")
        #expect(report["saved"] == "app,id,pane", "more than the privacy text says: \(report)")
        #expect(report["listed"] == "30 none", "\(report)")
        #expect(report["chatSwitched"] == "com.tinyspeck.slackmacgap window field." && report["chatSwitchedAfterRestart"] == "com.tinyspeck.slackmacgap app.",
                "its box showed another chat before it was asked, so the one typing began in isn't where it was asked: \(report)")
    }

    @Test func aChatFoundLateIsNotOpenedOverWhatTheUserDoesMeanwhile() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-moves-on")
        #expect(report["nothingElse"] == "com.tinyspeck.slackmacgap opens slack://channel?team=T024BE7LD&id=C024BE91L&thread_ts=1766700000.000100 app.",
                "\(report)")
        #expect(report["anotherTask"] == "com.apple.Notes window app.", "the first task's chat covers the second's: \(report)")
        #expect(report["typing"] == "" && report["clicking"] == "", "Slack comes in front of what the user is at now: \(report)")
        #expect(report["doubleClick"] == report["nothingElse"], "a double click on a task doesn't open its chat: \(report)")
        #expect(report["failed"] == "com.example.slow terminal.", "\(report)")
        #expect(report["failedLate"] == "com.example.slow com.apple.Notes window app." && report["failedUnnoticed"] == "com.example.slow",
                "Terminal opens over what the user went on to: \(report)")
        #expect(report["asksUnderway"] == "com.example.wandering window app. terminal." && report["timedOut"] == nil,
                "a prompt waits until the field is found: \(report)")
        #expect(report["looksAtOnce"] == "1", "an older look can be answered after a newer one: \(report)")
        #expect(report["stillWatching"] == "0", "clicks are still listened to once the way back is over: \(report)")
    }

    @Test func whatClaudeAnsweredIsShownOnceBackUnlessItWentInByItself() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-shows-result")
        #expect(report["done"] == "closed com.apple.Notes Task 1: It timed out.", "\(report)")
        for other in ["failed", "asks", "works", "putIn"] {
            #expect(Set((report[other] ?? "").split(separator: " ")) == ["closed"], "an earlier task's result stays, or one shows that isn't there (\(other)): \(report)")
        }
        #expect(report["doneSince"] == "closed com.apple.Notes Task 4: It timed out.", "what was last polled doesn't know it is done: \(report)")
        #expect(report["asksInItsReply"] == "closed com.apple.Notes : Which Friday?" && report["answeredSince"] == "closed",
                "the question shows as the answer to its answer: \(report)")
        for underway in ["wentOnUnderway", "finishedUnderway"] {
            #expect(report[underway] == "closed com.example.slow : See you on Friday.", "what shows on arrival is what it was on leaving (\(underway)): \(report)")
        }
        #expect(report["answeredUnderway"] == "closed com.example.slow : It timed out.", "Terminal opens for a prompt answered on the way: \(report)")
        #expect(report["worksAsItIsRead"] == "closed" && report["answersAsItIsRead"] == "closed com.example.slow : Or on Monday.",
                "what is written while the reply is read shows, or is lost: \(report)")
        for underway in ["stopsUnderway", "stopsWithNoFieldFound"] {
            #expect(report[underway] == "com.example.slow window app. terminal." && report["timedOut"] == nil,
                    "a prompt that came on the way isn't led to (\(underway)): \(report)")
        }
    }

    @Test func aResultIsNotWaitedForTwiceWhenClaudeCodeDoesNotAnswer() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-no-answer")
        #expect(report["waited"] == "once" && report["timedOut"] == nil, "the box could show long after the click: \(report)")
        #expect(report["foundTooLate"] == "closed", "\(report)")
    }

    @Test func whatChangesWhileATaskIsLookedUpCounts() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-overtaken")
        #expect(report["olderAnswersLast"] == "com.apple.Notes window app." && report["timedOut"] == nil,
                "Terminal opens for a prompt a newer look found answered: \(report)")
        #expect(report["boxGivenUp"] == "com.example.slow window app. com.example.slow : It timed out.",
                "the result goes neither in its box nor beside the caret: \(report)")
        #expect(report["toldLate"] == "", "a prompt a newer look found answered is told: \(report)")
    }

    @Test func theResultShownIsTheTasksAsItIsNow() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-shows-it-now")
        #expect(report["notAmongTheNewest"] == "closed com.apple.Notes old: Ask [EMAIL_1].", "the panel lists more than nine: \(report)")
        #expect(report["lost"] == "closed", "it shows in another chat than the one it was asked in: \(report)")
        #expect(report["hidden"] == "closed com.apple.Notes ann@example.com: Ask ann@example.com.", "\(report)")
        #expect(report["worksAgain"] == "closed", "the answer before last shows as the result: \(report)")
        #expect(report["stillAmongTheLast"] == "Ask ann@example.com." && report["noLongerAmongThem"] == "Ask [EMAIL_1].",
                "what was hidden is kept for longer than the last 30 tasks: \(report)")
    }

    @Test func terminalDoesNotOpenOverWhatTheUserWentOnTo() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-terminal")
        #expect(report["nothingElse"] == "terminal.", "\(report)")
        #expect(report["clicking"] == "", "Terminal comes in front of what the user is at now: \(report)")
        #expect(report["asked"] == "terminal." && report["askedThenClicking"] == "", "\(report)")
        #expect(report["askedThenAnotherTask"] == "com.apple.Notes window app.", "the first task's Terminal covers where the second was asked: \(report)")
        #expect(report["clickingAsItOpens"] == "", "Terminal comes in front of what was clicked while it was opening: \(report)")
        #expect(report["stillWatching"] == "0", "\(report)")
    }

    @Test func aReplyThatIsAQuestionIsAResultToo() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-question")
        #expect(report["told"] == "done: Which Friday?,needs you: Terminal" && report["leadBack"] == "true,false",
                "a prompt of Claude Code's is answered in Terminal, a reply is read where it was asked for: \(report)")
        #expect(report["opened"] == "com.apple.Notes window app. terminal." && report["shown"] == "com.apple.Notes aaaaaaa1: Which Friday?", "\(report)")
        #expect(report["toldAgain"] == "", "the same reply is told twice: \(report)")
        #expect(report["afterTheAnswer"] == "done: See you on Friday." && report["timedOut"] == nil, "what follows its answer isn't told: \(report)")
        #expect(report["toldOnceDoneToo"] == "", "the same reply is told once more when Claude Code calls the task done: \(report)")
    }

    @Test func aQuestionForAMessageBoxGoesInAndWhatFollowsIsToldAndShown() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-question-in-box")
        #expect(report["wrote"] == "Which Friday?" && report["toldOfIt"] == "" && report["onTheWay"] == "0",
                "the draft doesn't go back into its message box: \(report)")
        #expect(report["afterRestart"] == "untold putIn", "\(report)")
        #expect(report["openedBeforeTheAnswer"] == "", "a question that is in its box is shown beside the caret too: \(report)")
        #expect(report["openedWhileItWorksOn"] == "", "the question shows as the answer to its answer: \(report)")
        #expect(report["openedBeforeItIsTold"]?.hasSuffix(": See you on Friday.") == true, "the question in the box hides what follows: \(report)")
        #expect(report["afterTheAnswer"] == "done: See you on Friday." && report["shownLater"] == "none 0",
                "what follows is neither told nor shown beside the caret: \(report)")
        #expect(report["waitingAnswered"] == "done: See you on Friday. let go", "the question still goes in after its answer: \(report)")
        #expect(report["waiting"] == "done" && report["waitingAfterRestart"] == "done: Which Friday?" && report["timedOut"] == nil,
                "a question still waiting for its box is lost with a restart: \(report)")
    }

    @Test func aQuestionAnsweredBeforeItWentInIsNotPutInItsBox() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-answered-first")
        #expect(report["whileTheBoxHoldsText"] == "done: my own" && report["onceItIsEmpty"] == ": let go" && report["leftToTell"] == "0", "a question goes in after its answer: \(report)")
        #expect(report["aDayLater"] == ": let go", "a question asked long ago goes in after its answer: \(report)")
        #expect(report["whenNobodyCanTell"] == ": held" && report["whenNotAnswered"] == "Which Friday?" && report["timedOut"] == nil, "a question nobody answered yet doesn't go in, or goes in unchecked: \(report)")
    }

    @Test func aQuestionAnsweredByTheTimeAnotherTaskEndsIsNotPutInItsBox() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-answered-among-others")
        #expect(report["whileTheBoxHoldsText"] == "done: my own", "the question isn't waiting for its box: \(report)")
        #expect(report["written"] == "A:Lunch at noon." && report["told"] == "done: See you on Friday." && report["timedOut"] == nil, "a question goes in after its answer: \(report)")
    }

    @Test func aNotificationAcceptedLateLeavesTheReplyAfterItOnItsWay() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-accepted-late")
        #expect(report["told"] == "done: Which Friday?,done: See you on Friday." && report["timedOut"] == nil, "\(report)")
        #expect(report["firstAccepted"] == "1" && report["bothAccepted"] == "0", "a restart loses a reply not told yet: \(report)")
    }

    @Test func aNewTaskIsLookedAtSoonWhileAnOlderOneWaits() throws {
        let report = try ControllerOffMainChild.run("agent-monitor-soon")
        #expect(report["whileAllWait"] == "later" && report["afterANewTask"] == "soon" && report["afterOneMore"] == "at the same time" && report["onceListed"] == "later soon", "a new task is told minutes late: \(report)")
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
        static var held: [@MainActor () -> Void] = []
        static var ahead: TimeInterval = 0
        static var now: Date {
            get { Date().addingTimeInterval(ahead) }
            set { ahead = newValue.timeIntervalSinceNow }
        }
        static var moments: [[String: Data]] = []
        static var told: [UNNotificationContent] = []
        static let host = AgentMonitorHost(load: { saved[$0] }, store: { data, key in
            saved[key] = data
            guard countsSaved else { return }
            fewestSaved = min(fewestSaved, savedTasks.count)
            moments.append(saved)
        }, askToNotify: {}, notify: { request, accepted in
            told.append(request.content)
            if accepts { accepted() } else { held.append(accepted) }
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

        static var leadToChat: String { told.map { "\($0.userInfo["agentGoesBack"] as? Bool == true)" }.joined(separator: ",") }

        static func run(_ way: String) {
            guard installClaude() else { return AgentReturnRound.say("claude", "none") }
            switch way {
            case "agent-monitor-told": toldAsEnded()
            case "agent-monitor-untold": untold()
            case "agent-monitor-emoji": answeredWithAnEmoji()
            case "agent-monitor-forgets": forgetsOld()
            case "agent-monitor-late": tooLateForItsBox()
            case "agent-monitor-put": putInAtOnce()
            case "agent-monitor-goes-back": goesBack()
            case "agent-monitor-moves-on": movesOn()
            case "agent-monitor-shows-result": showsResult()
            case "agent-monitor-shows-it-now": showsItAsItIsNow()
            case "agent-monitor-terminal": terminalMeanwhile()
            case "agent-monitor-no-answer": noAnswer()
            case "agent-monitor-overtaken": overtaken()
            case "agent-monitor-question": repliedWithAQuestion()
            case "agent-monitor-question-in-box": questionForABox()
            case "agent-monitor-soon": looksSoon()
            case "agent-monitor-answered-first": answeredFirst()
            case "agent-monitor-accepted-late": acceptedLate()
            case "agent-monitor-answered-among-others": answeredAmongOthers()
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

        static func end(_ states: [(id: String, state: String)], reply: String = "It timed out.") {
            let transcripts = ClaudeAgents.projectsRoot.appendingPathComponent("agent", isDirectory: true)
            try? FileManager.default.createDirectory(at: transcripts, withIntermediateDirectories: true)
            let line = #"{"type":"assistant","message":{"content":[{"type":"text","text":"REPLY"}]}}"#.replacingOccurrences(of: "REPLY", with: reply)
            for (id, _) in states { try? Data(line.utf8).write(to: transcripts.appendingPathComponent(id + ".jsonl")) }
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
            try? FileManager.default.removeItem(at: ClaudeAgents.projectsRoot.appendingPathComponent("agent/aaaaaaa3.jsonl"))
            poll(monitor, untilTold: 4)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("leadBack", leadToChat)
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

        static func asked(_ id: String, with keeper: AgentReturnKeeper) -> AgentMonitor? { asked([id], with: keeper) }

        static func asked(_ ids: [String], with keeper: AgentReturnKeeper, spots: AgentSpots? = nil) -> AgentMonitor? {
            let round = AgentReturnRound.self
            guard let place = AgentPlace(app: round.slack, place: round.ann, pane: .chat("D024BE91L", in: "T024BE7LD")) else { return nil }
            keeper.interval = 60
            keeper.readers.secureInput = { false }
            let monitor = AgentMonitor(host: host, keeper: keeper, spots: spots)
            start(ids, with: monitor)
            for id in ids { keeper.began(id, at: place, in: FieldIdentity(element: "A" as CFString)) }
            round.wait { await keeper.look() }
            end(ids.map { ($0, "done") })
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
            let prompts = (1...9).map { AgentSession(id: "asks\($0)", sessionId: "asks\($0)", state: "blocked", startedAt: 500) }
            try? JSONEncoder().encode(prompts + sessions.suffix(1)).write(to: home.appendingPathComponent("sessions.json"))
            say("amongOldPrompts")
        }

        static func putInAtOnce() {
            let ((keeper, box), spots) = (keeperOfOneBox(), spots())
            guard let monitor = asked(["aaaaaaa1"], with: keeper, spots: spots) else { return AgentReturnRound.say("place", "none") }
            monitor.poll()
            AgentReturnRound.wait { while !savedTasks.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            AgentReturnRound.say("wrote", box.text("A"))
            AgentReturnRound.say("holdsUpdatesOff", monitor.hasRunningTask)
            AgentReturnRound.say("told", titles)
            AgentReturnRound.say("saved", savedTasks.count)
            let restarted = AgentReturnKeeper()
            _ = AgentMonitor(host: host, keeper: restarted)
            AgentReturnRound.say("listedAfterRestart", restarted.shown["aaaaaaa1"].map { "\($0.stage)" } ?? "none")
            mark([("aaaaaaa1", AgentSpot(app: "com.apple.Notes"))], in: spots)
            for key in ["backAtItsBox", "repliedSince"] {
                if key == "repliedSince" { end([("aaaaaaa1", "done")], reply: "See you on Friday.") }
                results.withLock { $0 = [] }
                monitor.goBack(to: "aaaaaaa1")
                RunLoop.main.run(until: Date().addingTimeInterval(0.7))
                AgentReturnRound.say(key, results.withLock { $0.joined(separator: " ") })
            }
        }

        static let steps = Locked(initialState: [String]())
        static let presses = Locked(initialState: [AgentSpotVisit.Press]())
        static let results = Locked(initialState: [String]())
        static func step(_ step: String) { steps.withLock { $0.append(step) } }

        nonisolated static let stillShown = AgentPane.thread("C024BE91L-1766700000.000100", in: "T024BE7LD")

        nonisolated static let slow = "com.example.slow"
        nonisolated static let wandering = "com.example.wandering"
        static let failures = Locked(initialState: [@MainActor @Sendable (Bool) -> Void]())

        static func spots(isOnScreen: @escaping @Sendable (AgentSpot) -> Bool = { $0.pane == stillShown },
                          isStillInItsChat: @escaping @Sendable (AgentSpot) -> Bool = { $0.pane != .unknown },
                          lastKey: @escaping @Sendable () -> TimeInterval = { 0 }) -> AgentSpots {
            let (steps, presses, results) = (steps, presses, results)
            return AgentSpots(AgentSpotReaders(frontmost: { nil }, isStillInItsChat: isStillInItsChat, surroundings: { _ in AgentSpotAccess.Surroundings(window: AXUIElementCreateSystemWide()) }, isOnScreen: isOnScreen, openLink: { link, app, done in
                step("\(app) opens \(link.absoluteString)")
                done(true)
            }, openApp: { app, done in
                step(app)
                if app == slow { return failures.withLock { $0.append(done) } }
                done(app != "com.example.gone")
            }, lastInput: { (lastKey(), 0) }, watchPresses: { note in
                presses.withLock { $0.append(note) }
                return { presses.withLock { _ = $0.popLast() } }
            }, goBack: { spot, visit, arrived in
                steps.withLock { $0.append((spot.surroundings == nil ? "" : "window ") + (spot.field == nil ? "app." : "field.")) }
                arrived(false)
                while spot.app == wandering, !visit.isOver { try? await Task.sleep(for: .milliseconds(5)) }
                return .app
            }, showResult: { result, spot, _ in
                guard let result = await result() else { return }
                results.withLock { $0.append("\(spot.app) \(result.title): \(result.text)") }
            }, hideResult: {
                results.withLock { $0.append("closed") }
            }, load: { saved["agentSpots"] }, store: { saved["agentSpots"] = $0 }))
        }

        static func open(_ ids: [String], with spots: AgentSpots,
                         by going: @escaping @MainActor (AgentMonitor, String) -> Void = { $0.open($1) }) -> String {
            var terminal = host
            terminal.openTerminal = opensTerminal {}
            let monitor = AgentMonitor(host: terminal, keeper: AgentReturnKeeper(), spots: spots)
            steps.withLock { $0 = [] }
            AgentReturnRound.wait {
                _ = try? await monitor.list()
                for (count, id) in ids.enumerated() {
                    going(monitor, id)
                    while steps.withLock({ $0.filter { $0.hasSuffix(".") }.count }) == count { try? await Task.sleep(for: .milliseconds(5)) }
                }
            }
            return steps.withLock { $0.joined(separator: " ") }
        }

        static func mark(_ asked: [(id: String, spot: AgentSpot)], in spots: AgentSpots) {
            let changes = Locked(initialState: 0)
            let observer = NotificationCenter.default.addObserver(forName: .allInOneIMEAgentSpotsChanged, object: spots, queue: .main) { _ in
                changes.withLock { $0 += 1 }
            }
            for (id, spot) in asked { spots.mark(spot)(id) }
            AgentReturnRound.wait { while changes.withLock({ $0 }) < asked.count { try? await Task.sleep(for: .milliseconds(5)) } }
            NotificationCenter.default.removeObserver(observer)
        }

        static func goesBack() {
            let (round, box) = (AgentReturnRound.self, FieldIdentity(element: "A" as CFString))
            let asked = [("aaaaaaa1", AgentSpot(app: round.slack, pane: .chat("D024BE91L", in: "T024BE7LD"), field: box)),
                         ("aaaaaaa2", AgentSpot(app: "com.apple.Notes", field: box)), ("aaaaaaa3", AgentSpot(app: "com.apple.Notes", field: box)),
                         ("aaaaaaa4", AgentSpot(app: "com.example.gone", field: box)),
                         ("aaaaaaa5", AgentSpot(app: round.slack, pane: stillShown, field: box))]
            let ids = asked.map(\.0) + ["aaaaaaa6"]
            end(ids.map { ($0, $0 == "aaaaaaa3" ? "blocked" : "done") })
            let spots = spots()
            mark(asked, in: spots)
            round.say("opened", open(ids, with: spots))
            func turns(_ state: String) { end(ids.map { ($0, $0 == "aaaaaaa3" ? state : "done") }) }
            round.say("answeredSince", open(["aaaaaaa3"], with: spots) { monitor, id in
                turns("working")
                monitor.goBack(to: id)
            })
            round.say("toldItIsDone", open(["aaaaaaa3"], with: spots) { $0.follow($1, goesBack: true) })
            round.say("toldItWaits", open(["aaaaaaa3"], with: spots) { $0.follow($1, goesBack: false) })
            _ = open(["aaaaaaa3"], with: spots) { monitor, id in
                turns("blocked")
                monitor.open(id)
            }
            round.wait { while steps.withLock({ $0.last != "terminal." }) { try? await Task.sleep(for: .milliseconds(5)) } }
            round.say("stopsSince", steps.withLock { $0.joined(separator: " ") })
            round.say("goesOnSince", open(["aaaaaaa3"], with: spots) { monitor, id in
                turns("done")
                monitor.open(id)
            })
            round.say("asksInThePanel", open(["aaaaaaa3"], with: spots) { monitor, id in
                let asks = ids.map { AgentSession(id: $0, sessionId: $0, state: $0 == id ? "blocked" : "done") }
                try? JSONEncoder().encode(asks).write(to: home.appendingPathComponent("sessions.json"))
                monitor.open(id, asksInTerminal: true)
            })
            goesBackToNoReply(in: spots, others: ids)
            round.say("afterRestart", open(Array(ids.prefix(2)), with: Self.spots()))
            let kept = saved["agentSpots"].flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [[String: Any]] ?? []
            round.say("saved", Set(kept.flatMap(\.keys)).sorted().joined(separator: ","))
            let damaged = kept.map { $0["id"] as? String == "aaaaaaa1" ? $0.merging(["app": 1]) { $1 } : $0 }
            saved["agentSpots"] = try? JSONSerialization.data(withJSONObject: damaged)
            round.say("afterDamage", Self.spots().ids.sorted().joined(separator: ","))
            mark((1...30).map { ("newer\($0)", AgentSpot(app: "com.apple.Notes")) }, in: spots)
            round.say("listed", "\(spots.ids.count) \(spots.app(of: "aaaaaaa1") ?? "none")")
            let switched = Self.spots(isStillInItsChat: { _ in false })
            mark(Array(asked.prefix(1)), in: switched)
            round.say("chatSwitched", open(["aaaaaaa1"], with: switched))
            round.say("chatSwitchedAfterRestart", open(["aaaaaaa1"], with: Self.spots()))
        }

        static func goesBackToNoReply(in spots: AgentSpots, others ids: [String]) {
            let transcript = ClaudeAgents.projectsRoot.appendingPathComponent("agent/aaaaaaa2.jsonl")
            for (key, state) in [("endedWithoutAWord", "done"), ("failedWithoutAWord", "failed"), ("inItsBoxAndCleanedUp", "done")] {
                end(ids.map { ($0, $0 == "aaaaaaa2" ? state : "done") })
                try? FileManager.default.removeItem(at: transcript)
                saved["agentResultsPutIn"] = key == "inItsBoxAndCleanedUp" ? try? JSONEncoder().encode(["aaaaaaa2"]) : nil
                _ = open(["aaaaaaa2"], with: spots)
                if key != "inItsBoxAndCleanedUp" {
                    AgentReturnRound.wait { while steps.withLock({ $0.last != "terminal." }) { try? await Task.sleep(for: .milliseconds(5)) } }
                }
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                AgentReturnRound.say(key, steps.withLock { $0.joined(separator: " ") })
            }
            saved["agentResultsPutIn"] = nil
            end(ids.map { ($0, "done") })
        }

        static func movesOn() {
            let (isLookedFor, isFound, lastKey) = (Locked(initialState: false), DispatchSemaphore(value: 0), Locked(initialState: 0.0))
            let spots = spots(isOnScreen: { _ in
                isLookedFor.withLock { $0 = true }
                isFound.wait()
                return false
            }, lastKey: { lastKey.withLock { $0 } })
            mark([("aaaaaaa1", AgentSpot(app: AgentReturnRound.slack, pane: stillShown)), ("aaaaaaa2", AgentSpot(app: "com.apple.Notes")),
                  ("aaaaaaa3", AgentSpot(app: slow)), ("aaaaaaa4", AgentSpot(app: wandering))], in: spots)
            func open(_ key: String, meanwhile: () -> Void) {
                steps.withLock { $0 = [] }
                isLookedFor.withLock { $0 = false }
                spots.goBack(to: "aaaaaaa1") { _ in step("terminal.") }
                AgentReturnRound.wait { while !isLookedFor.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(5)) } }
                meanwhile()
                isFound.signal()
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                AgentReturnRound.say(key, steps.withLock { $0.joined(separator: " ") })
            }
            open("nothingElse") {}
            open("anotherTask") { spots.goBack(to: "aaaaaaa2") { _ in } }
            open("typing") { lastKey.withLock { $0 = ProcessInfo.processInfo.systemUptime } }
            lastKey.withLock { $0 = 0 }
            func press(_ clicks: Int) { presses.withLock { $0.last }?(ProcessInfo.processInfo.systemUptime, clicks) }
            open("clicking") { press(1) }
            open("doubleClick") { press(2) }
            func fail(_ key: String, meanwhile: () -> Void) {
                steps.withLock { $0 = [] }
                spots.goBack(to: "aaaaaaa3") { _ in step("terminal.") }
                meanwhile()
                failures.withLock { $0.popLast() }?(false)
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                AgentReturnRound.say(key, steps.withLock { $0.joined(separator: " ") })
            }
            fail("failed") {}
            fail("failedLate") { spots.goBack(to: "aaaaaaa2") { _ in } }
            fail("failedUnnoticed") { press(1) }
            steps.withLock { $0 = [] }
            let (finds, looking, atOnce) = (Locked(initialState: [nil, true]), Locked(initialState: 0), Locked(initialState: 0))
            spots.goBack(to: "aaaaaaa4", looking: { _ in
                let count = looking.withLock { $0 += 1; return $0 }
                atOnce.withLock { $0 = max($0, count) }
                try? await Task.sleep(for: .milliseconds(50))
                looking.withLock { $0 -= 1 }
                return AgentSpots.Found(goesOnInTerminal: finds.withLock { $0.popLast() ?? nil })
            }, otherwise: { _ in step("terminal.") })
            AgentReturnRound.wait { while steps.withLock({ $0.last != "terminal." }) { try? await Task.sleep(for: .milliseconds(5)) } }
            AgentReturnRound.say("asksUnderway", steps.withLock { $0.joined(separator: " ") })
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            AgentReturnRound.say("looksAtOnce", atOnce.withLock { $0 })
            AgentReturnRound.say("stillWatching", presses.withLock { $0.count })
        }

        static func showsResult() {
            let states = ["done", "failed", "blocked", "working", "done"]
            let sessions = states.enumerated().map { number, state in
                AgentSession(id: "aaaaaaa\(number + 1)", sessionId: "aaaaaaa\(number + 1)", name: "Task \(number + 1)", state: state)
            }
            let ids = sessions.map(\.shortID)
            end(ids.map { ($0, "done") })
            func list(_ sessions: [AgentSession]) {
                try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
            }
            list(sessions)
            saved["agentResultsPutIn"] = try? JSONEncoder().encode(["aaaaaaa5"])
            let spots = spots()
            mark(ids.map { ($0, AgentSpot(app: $0 == "aaaaaaa5" ? AgentReturnRound.slack : "com.apple.Notes")) }, in: spots)
            func show(_ key: String, _ id: String, isShown: Bool, from going: @escaping @MainActor (AgentMonitor, String) -> Void = { $0.goBack(to: $1) }) {
                results.withLock { $0 = [] }
                _ = open([id], with: spots, by: going)
                if isShown { AgentReturnRound.wait { while results.withLock({ $0.count < 2 }) { try? await Task.sleep(for: .milliseconds(5)) } } }
                RunLoop.main.run(until: Date().addingTimeInterval(isShown ? 0.1 : 0.7))
                AgentReturnRound.say(key, results.withLock { $0.joined(separator: " ") })
            }
            show("done", "aaaaaaa1", isShown: true)
            for (key, id) in zip(["failed", "asks", "works", "putIn"], ids.dropFirst()) { show(key, id, isShown: false) }
            show("doneSince", "aaaaaaa4", isShown: true) { monitor, id in
                list(sessions.map { $0.shortID == id ? AgentSession(id: id, sessionId: id, name: "Task 4", state: "done") : $0 })
                monitor.goBack(to: id)
            }
            mark([("aaaaaaa6", AgentSpot(app: "com.apple.Notes"))], in: spots)
            say("aaaaaaa6", "Which Friday?", turn: "t1")
            show("asksInItsReply", "aaaaaaa6", isShown: true)
            show("answeredSince", "aaaaaaa6", isShown: false) { monitor, id in
                answer(id)
                monitor.goBack(to: id)
            }
            mark([("aaaaaaa7", AgentSpot(app: slow))], in: spots)
            for (key, state) in [("wentOnUnderway", "blocked"), ("finishedUnderway", "working")] {
                say("aaaaaaa7", "Which Friday?", turn: "t1", state: state, status: state == "working" ? "busy" : "idle")
                show(key, "aaaaaaa7", isShown: true) { monitor, id in
                    monitor.goBack(to: id)
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        say(id, "See you on Friday.", turn: "t2", state: "done")
                        failures.withLock { $0.popLast() }?(true)
                    }
                }
            }
            for (key, id, pane) in [("stopsUnderway", "aaaaaaa8", AgentPane.unknown), ("stopsWithNoFieldFound", "aaaaaaa9", stillShown)] {
                mark([(id, AgentSpot(app: slow, pane: pane))], in: spots)
                end([(id, "working")])
                _ = open([id], with: spots) { monitor, id in
                    monitor.goBack(to: id)
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        end([(id, "blocked")])
                        failures.withLock { $0.popLast() }?(true)
                    }
                }
                AgentReturnRound.wait { while steps.withLock({ $0.last != "terminal." }) { try? await Task.sleep(for: .milliseconds(5)) } }
                AgentReturnRound.say(key, steps.withLock { $0.joined(separator: " ") })
            }
            end([("aaaaaaa8", "blocked")])
            show("answeredUnderway", "aaaaaaa8", isShown: true) { monitor, id in
                monitor.goBack(to: id)
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    end([(id, "done")])
                    failures.withLock { $0.popLast() }?(true)
                }
            }
            goesOnAsItIsRead { show($0, $1, isShown: $2, from: $3) }
        }

        static func goesOnAsItIsRead(_ show: (_ key: String, _ id: String, _ isShown: Bool, _ going: @escaping @MainActor (AgentMonitor, String) -> Void) -> Void) {
            let (id, transcript) = ("aaaaaaa7", ClaudeAgents.projectsRoot.appendingPathComponent("agent/aaaaaaa7.jsonl"))
            let (sessions, later) = (home.appendingPathComponent("sessions.json"), home.appendingPathComponent("later", isDirectory: true))
            guard install("""
                #!/bin/sh
                cat "$HOME/sessions.json"
                if [ -d "$HOME/later" ]; then
                    cat "$HOME/later/transcript" > "\(transcript.path)"
                    cat "$HOME/later/sessions" > "$HOME/sessions.json"
                    rm -r "$HOME/later"
                fi
                """) else { return AgentReturnRound.say("claude", "none") }
            for (key, state) in [("worksAsItIsRead", "working"), ("answersAsItIsRead", "done")] {
                say(id, "See you on Friday.", turn: "t1", state: "done")
                show(key, id, state == "done") { monitor, id in
                    monitor.goBack(to: id)
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        say(id, "Or on Monday.", turn: "t2", state: state)
                        try? FileManager.default.createDirectory(at: later, withIntermediateDirectories: true)
                        try? FileManager.default.copyItem(at: transcript, to: later.appendingPathComponent("transcript"))
                        try? FileManager.default.copyItem(at: sessions, to: later.appendingPathComponent("sessions"))
                        say(id, "See you on Friday.", turn: "t1", state: "done")
                        failures.withLock { $0.popLast() }?(true)
                    }
                }
            }
        }

        static func showsItAsItIsNow() {
            let states = ["old", "again", "lost", "[EMAIL_1]"]
            let sessions = states.enumerated().map { number, name in
                AgentSession(id: "aaaaaaa\(number + 1)", sessionId: "aaaaaaa\(number + 1)", name: name, state: "done", startedAt: 1000 + Double(number))
            }
            end(sessions.map { ($0.shortID, "done") }, reply: "Ask [EMAIL_1].")
            func list(_ sessions: [AgentSession]) {
                try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
            }
            let newer = (1...9).map { AgentSession(id: "newer\($0)", sessionId: "newer\($0)", state: "done", startedAt: 2000 + Double($0)) }
            let spots = spots()
            mark(sessions.map {
                ($0.shortID, AgentSpot(app: $0.name == "lost" ? AgentReturnRound.slack : "com.apple.Notes",
                                       pane: $0.name == "lost" ? .chat("D024BE91L", in: "T024BE7LD") : .unknown))
            }, in: spots)
            if let values = Redaction(RedactionSettings(enabled: true), known: [.init(kind: .email, number: 1, value: "ann@example.com")]) {
                spots.keep(values, hiddenFrom: "aaaaaaa4")
            }
            func show(_ key: String, _ id: String, meanwhile: @escaping @MainActor () -> Void = {}) {
                results.withLock { $0 = [] }
                _ = open([id], with: spots) { monitor, id in
                    meanwhile()
                    monitor.goBack(to: id)
                }
                RunLoop.main.run(until: Date().addingTimeInterval(0.7))
                AgentReturnRound.say(key, results.withLock { $0.joined(separator: " ") })
            }
            list(newer + sessions)
            show("notAmongTheNewest", "aaaaaaa1")
            list(sessions)
            show("lost", "aaaaaaa3")
            show("hidden", "aaaaaaa4")
            show("worksAgain", "aaaaaaa2") {
                list(sessions.map { $0.name == "again" ? AgentSession(id: $0.shortID, sessionId: $0.sessionId, name: "again", state: "working") : $0 })
                now += 60
            }
            mark([("aaaaaaa4", AgentSpot(app: "com.apple.Notes"))], in: spots)
            mark((1..<AgentTaskList.limit).map { ("later\($0)", AgentSpot(app: "com.apple.Notes")) }, in: spots)
            AgentReturnRound.say("stillAmongTheLast", spots.restore("Ask [EMAIL_1].", of: "aaaaaaa4"))
            mark([("oneMore", AgentSpot(app: "com.apple.Notes"))], in: spots)
            AgentReturnRound.say("noLongerAmongThem", spots.restore("Ask [EMAIL_1].", of: "aaaaaaa4"))
        }

        static func opensTerminal(_ meanwhile: @escaping @Sendable () -> Void) -> @Sendable (
            [String], String?, @escaping @Sendable () -> Bool
        ) async throws -> Bool {
            let steps = steps
            return { _, _, isOver in
                meanwhile()
                if isOver() { return false }
                steps.withLock { $0.append("terminal.") }
                return true
            }
        }

        static func noAnswer() {
            end([("aaaaaaa1", "done")])
            var impatient = host
            impatient.timeForResult = 0
            let spots = spots()
            mark([("aaaaaaa1", AgentSpot(app: "com.apple.Notes"))], in: spots)
            let tooLate = AgentMonitor(host: impatient, keeper: AgentReturnKeeper(), spots: spots)
            now = Date().addingTimeInterval(1)
            AgentReturnRound.wait { _ = try? await tooLate.list() }
            tooLate.goBack(to: "aaaaaaa1")
            RunLoop.main.run(until: Date().addingTimeInterval(0.7))
            AgentReturnRound.say("foundTooLate", results.withLock { $0.joined(separator: " ") })
            guard install("#!/bin/sh\nexec sleep 30") else { return AgentReturnRound.say("claude", "none") }
            impatient.timeForResult = 2
            let monitor = AgentMonitor(host: impatient, keeper: AgentReturnKeeper(), spots: spots)
            let start = ProcessInfo.processInfo.systemUptime
            monitor.goBack(to: "aaaaaaa1")
            AgentReturnRound.wait { while presses.withLock({ !$0.isEmpty }) { try? await Task.sleep(for: .milliseconds(20)) } }
            let waited = ProcessInfo.processInfo.systemUptime - start
            AgentReturnRound.say("waited", waited < 1.5 ? "not at all" : waited < 3.5 ? "once" : "twice")
        }

        static func overtaken() {
            let (round, keeper) = (AgentReturnRound.self, AgentReturnKeeper())
            guard let place = AgentPlace(app: round.slack, place: round.ann, pane: .chat("D024BE91L", in: "T024BE7LD")), install("""
                #!/bin/sh
                cp "$HOME/sessions.json" "$HOME/seen$$"
                if mv "$HOME/hold" "$HOME/held" 2>/dev/null; then
                    while [ ! -f "$HOME/goOn" ]; do sleep 0.02; done
                    rm "$HOME/goOn" "$HOME/held"
                fi
                cat "$HOME/seen$$"
                """) else { return round.say("place", "none") }
            func touch(_ name: String) { _ = FileManager.default.createFile(atPath: home.appendingPathComponent(name).path, contents: nil) }
            keeper.interval = 60
            keeper.readers.secureInput = { false }
            keeper.readers.frontmost = { "com.apple.Safari" }
            keeper.readers.read = { _, _, _ in nil }
            let (spots, held) = (spots(), home.appendingPathComponent("held").path)
            mark([("aaaaaaa1", AgentSpot(app: "com.apple.Notes")), ("aaaaaaa2", AgentSpot(app: slow))], in: spots)
            var terminal = host
            terminal.openTerminal = opensTerminal {}
            var awaited = AgentWatch()
            awaited.add(AgentWatch.Task(id: "aaaaaaa3", prompt: "ask"))
            saved["agentWatch"] = try? JSONEncoder().encode(awaited)
            let monitor = AgentMonitor(host: terminal, keeper: keeper, spots: spots)
            func whileHeld(_ meanwhile: () -> Void) {
                round.wait { while !FileManager.default.fileExists(atPath: held) { try? await Task.sleep(for: .milliseconds(5)) } }
                meanwhile()
                touch("goOn")
            }
            func finish(_ key: String, meanwhile: () -> Void) {
                whileHeld(meanwhile)
                round.wait { while !steps.withLock({ $0.contains { $0.hasSuffix(".") } }) { try? await Task.sleep(for: .milliseconds(5)) } }
                RunLoop.main.run(until: Date().addingTimeInterval(0.7))
                round.say(key, (steps.withLock { $0 } + results.withLock { $0.filter { $0 != "closed" } }).joined(separator: " "))
                steps.withLock { $0 = [] }
                results.withLock { $0 = [] }
            }
            end([("aaaaaaa1", "blocked")])
            touch("hold")
            monitor.open("aaaaaaa1", asksInTerminal: true)
            finish("olderAnswersLast") {
                end([("aaaaaaa1", "working")])
                round.wait { _ = try? await monitor.list() }
            }
            end([("aaaaaaa2", "done")])
            keeper.began("aaaaaaa2", at: place, in: FieldIdentity(element: "A" as CFString))
            monitor.goBack(to: "aaaaaaa2")
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            end([("aaaaaaa2", "done")])
            touch("hold")
            failures.withLock { $0.popLast() }?(true)
            finish("boxGivenUp") { keeper.letGo("aaaaaaa2") }
            end([("aaaaaaa3", "blocked")])
            touch("hold")
            monitor.poll()
            whileHeld {
                end([("aaaaaaa3", "working")])
                round.wait { _ = try? await monitor.list() }
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.7))
            round.say("toldLate", titles)
        }

        static func terminalMeanwhile() {
            guard install("""
                #!/bin/sh
                echo asked >> "$HOME/asked"
                while [ ! -f "$HOME/answers" ]; do sleep 0.02; done
                cat "$HOME/sessions.json"
                """) else { return AgentReturnRound.say("claude", "none") }
            end([("aaaaaaa1", "done")])
            let (asked, answers) = (home.appendingPathComponent("asked"), home.appendingPathComponent("answers"))
            var terminal = host
            let (presses, clicksAsItOpens) = (presses, Locked(initialState: false))
            terminal.openTerminal = opensTerminal {
                if clicksAsItOpens.withLock({ $0 }) { presses.withLock { $0.last }?(ProcessInfo.processInfo.systemUptime, 1) }
            }
            let spots = spots()
            mark([("aaaaaaa2", AgentSpot(app: "com.apple.Notes"))], in: spots)
            let monitor = AgentMonitor(host: terminal, keeper: AgentReturnKeeper(), spots: spots)
            func open(_ key: String, by going: @MainActor (AgentMonitor, String) -> Void = { $0.goBack(to: $1) }, meanwhile: () -> Void = {}) {
                steps.withLock { $0 = [] }
                for file in [asked, answers] { try? FileManager.default.removeItem(at: file) }
                going(monitor, "aaaaaaa1")
                AgentReturnRound.wait { while !FileManager.default.fileExists(atPath: asked.path) { try? await Task.sleep(for: .milliseconds(5)) } }
                meanwhile()
                FileManager.default.createFile(atPath: answers.path, contents: nil)
                RunLoop.main.run(until: Date().addingTimeInterval(0.6))
                AgentReturnRound.say(key, steps.withLock { $0.joined(separator: " ") })
            }
            open("nothingElse") {}
            open("clicking") { presses.withLock { $0.last }?(ProcessInfo.processInfo.systemUptime, 1) }
            open("asked", by: { $0.openInTerminal($1) })
            open("askedThenClicking", by: { $0.openInTerminal($1) }, meanwhile: { presses.withLock { $0.last }?(ProcessInfo.processInfo.systemUptime, 1) })
            open("askedThenAnotherTask", by: { $0.openInTerminal($1) }, meanwhile: { spots.goBack(to: "aaaaaaa2") { _ in } })
            clicksAsItOpens.withLock { $0 = true }
            open("clickingAsItOpens", by: { $0.openInTerminal($1) })
            AgentReturnRound.say("stillWatching", presses.withLock { $0.count })
        }

        static func say(_ id: String, _ text: String, turn: String, state: String = "blocked", status: String = "idle", with others: [AgentSession] = []) {
            let answer = #"{"type":"assistant","uuid":"TURN","message":{"stop_reason":"end_turn","content":[{"type":"text","text":"TEXT"}]}}"#
            end([], reply: "")
            try? Data(answer.replacingOccurrences(of: "TURN", with: turn).replacingOccurrences(of: "TEXT", with: text).utf8)
                .write(to: ClaudeAgents.projectsRoot.appendingPathComponent("agent/\(id).jsonl"))
            let sessions = [AgentSession(id: id, sessionId: id, status: status, state: state)] + others
            try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
        }

        static func pollQuietly(_ monitor: AgentMonitor) {
            monitor.poll()
            RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        }

        static var bodies: String {
            let inTerminal = tr("点这里在终端里继续", "Click to go on in Terminal")
            guard !told.isEmpty else { return "" }
            return zip(titles.components(separatedBy: ","), told).map { "\($0): \($1.body == inTerminal ? "Terminal" : $1.body)" }.joined(separator: ",")
        }

        static func repliedWithAQuestion() {
            let (round, ids) = (AgentReturnRound.self, ["aaaaaaa1", "aaaaaaa2"])
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            start(ids, with: monitor)
            let prompt = AgentSession(id: ids[1], sessionId: ids[1], status: "waiting", state: "blocked")
            say(ids[0], "Which Friday?", turn: "t1", with: [prompt])
            poll(monitor, untilTold: 2)
            told.sort { ($0.userInfo["agent"] as? String ?? "") < ($1.userInfo["agent"] as? String ?? "") }
            round.say("told", bodies)
            round.say("leadBack", leadToChat)
            let spots = spots()
            mark(ids.map { ($0, AgentSpot(app: "com.apple.Notes")) }, in: spots)
            let first = open([ids[0]], with: spots)
            round.wait { while !results.withLock({ $0.contains { $0 != "closed" } }) { try? await Task.sleep(for: .milliseconds(5)) } }
            round.say("opened", first + " " + open([ids[1]], with: spots))
            round.say("shown", results.withLock { $0.filter { $0 != "closed" }.joined(separator: " ") })
            told = []
            pollQuietly(monitor)
            round.say("toldAgain", titles)
            say(ids[0], "See you on Friday.", turn: "t2", state: "done", with: [prompt])
            poll(monitor, untilTold: 1)
            round.say("afterTheAnswer", bodies)
            told = []
            say(ids[1], "Which Monday?", turn: "t5")
            poll(monitor, untilTold: 1)
            told = []
            say(ids[1], "Which Monday?", turn: "t5", state: "done")
            pollQuietly(monitor)
            round.say("toldOnceDoneToo", titles)
        }

        static func onTheWay() -> Int { saved["agentResultsOnTheirWay"].flatMap { try? JSONDecoder().decode(AgentWatch.self, from: $0) }?.tasks.count ?? 0 }

        static func acceptedLate() {
            let (round, id) = (AgentReturnRound.self, "aaaaaaa1")
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            start([id], with: monitor)
            accepts = false
            say(id, "Which Friday?", turn: "t1")
            poll(monitor, untilTold: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            say(id, "See you on Friday.", turn: "t2", state: "done")
            poll(monitor, untilTold: 2)
            round.say("told", bodies)
            held.first?()
            round.say("firstAccepted", onTheWay())
            held.last?()
            round.say("bothAccepted", onTheWay())
        }

        static func questionForABox() {
            let (round, id) = (AgentReturnRound.self, "aaaaaaa1")
            func putIn() -> Int { saved["agentResultsPutIn"].flatMap { try? JSONDecoder().decode([String].self, from: $0) }?.count ?? 0 }
            let (keeper, box) = keeperOfOneBox()
            guard let monitor = asked(id, with: keeper) else { return round.say("place", "none") }
            say(id, "Which Friday?", turn: "t1")
            monitor.poll()
            round.wait { while putIn() == 0 { try? await Task.sleep(for: .milliseconds(20)) } }
            round.say("wrote", box.text("A"))
            pollQuietly(monitor)
            round.say("toldOfIt", titles)
            round.say("onTheWay", onTheWay())
            let later = AgentReturnKeeper()
            let restarted = AgentMonitor(host: host, keeper: later)
            pollQuietly(restarted)
            round.say("afterRestart", "\(titles.isEmpty ? "untold" : titles) \(later.shown[id] == .putIn ? "putIn" : "none")")
            let spots = spots()
            mark([(id, AgentSpot(app: round.slack))], in: spots)
            func opened(isShown: Bool = false, once: @escaping @MainActor () -> Void = {}) -> String {
                results.withLock { $0 = [] }
                _ = open([id], with: spots) { monitor, id in
                    once()
                    monitor.goBack(to: id)
                }
                if isShown { round.wait { while results.withLock({ $0.count < 2 }) { try? await Task.sleep(for: .milliseconds(5)) } } }
                RunLoop.main.run(until: Date().addingTimeInterval(isShown ? 0.1 : 0.7))
                return results.withLock { $0.filter { $0 != "closed" }.joined(separator: " ") }
            }
            round.say("openedBeforeTheAnswer", opened())
            round.say("openedWhileItWorksOn", opened { answer(id) })
            say(id, "See you on Friday.", turn: "t2", state: "done")
            round.say("openedBeforeItIsTold", opened(isShown: true))
            poll(restarted, untilTold: 1)
            round.say("afterTheAnswer", bodies)
            round.say("shownLater", "\(later.shown[id] == nil ? "none" : "putIn") \(putIn())")
            (told, saved) = ([], [:])
            let waiting = AgentReturnKeeper()
            waiting.readers.frontmost = { "com.apple.Safari" }
            waiting.readers.read = { _, _, _ in nil }
            guard let kept = asked("aaaaaaa2", with: waiting) else { return round.say("place", "none") }
            say("aaaaaaa2", "Which Friday?", turn: "t3")
            poll(kept, untilTold: 1)
            round.say("waiting", titles)
            told = []
            poll(AgentMonitor(host: host, keeper: AgentReturnKeeper()), untilTold: 1)
            round.say("waitingAfterRestart", bodies)
            told = []
            say("aaaaaaa2", "See you on Friday.", turn: "t4", state: "done")
            poll(kept, untilTold: 1)
            round.say("waitingAnswered", "\(bodies) \(waiting.holds("aaaaaaa2") ? "held" : "let go")")
        }

        static func looksSoon() {
            let monitor = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            func next() -> String { monitor.looksNext.map { $0.timeIntervalSinceNow <= AgentMonitor.interval ? "soon" : "later" } ?? "never" }
            start(["aaaaaaa1"], with: monitor)
            end([("aaaaaaa1", "blocked")])
            poll(monitor, untilTold: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            AgentReturnRound.say("whileAllWait", next())
            start(["aaaaaaa2"], with: monitor)
            AgentReturnRound.say("afterANewTask", next())
            let due = monitor.looksNext
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            start(["aaaaaaa4"], with: monitor)
            AgentReturnRound.say("afterOneMore", monitor.looksNext == due ? "at the same time" : "later")
            end([("aaaaaaa1", "blocked"), ("aaaaaaa2", "blocked"), ("aaaaaaa4", "blocked")])
            pollQuietly(monitor)
            AgentReturnRound.wait { _ = try? await monitor.list() }
            let listed = next()
            start(["aaaaaaa3"], with: monitor)
            AgentReturnRound.say("onceListed", "\(listed) \(next())")
        }

        static func answer(_ id: String) {
            let answer = "\n" + #"{"type":"user","uuid":"u1","message":{"content":"The next one"}}"#
            guard let handle = try? FileHandle(forWritingTo: ClaudeAgents.projectsRoot.appendingPathComponent("agent/\(id).jsonl")) else { return }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(answer.utf8))
            try? handle.close()
            let sessions = [AgentSession(id: id, sessionId: id, status: "busy", state: "working")]
            try? JSONEncoder().encode(sessions).write(to: home.appendingPathComponent("sessions.json"))
        }

        static func answeredFirst() {
            let round = AgentReturnRound.self
            func whileFull(_ id: String) -> (AgentReturnKeeper, AgentBoxes, AgentMonitor)? {
                let (keeper, box) = keeperOfOneBox()
                guard let monitor = asked(id, with: keeper) else { return nil }
                box.set("A", round.ann, text: "my own")
                say(id, "Which Friday?", turn: "t1")
                told = []
                poll(monitor, untilTold: 1)
                return (keeper, box, monitor)
            }
            guard let (keeper, box, monitor) = whileFull("aaaaaaa1") else { return round.say("place", "none") }
            round.say("whileTheBoxHoldsText", "\(titles): \(box.text("A"))")
            answer("aaaaaaa1")
            box.set("A", round.ann)
            round.wait { for _ in 0..<3 { await keeper.look() } }
            round.say("onceItIsEmpty", "\(box.text("A")): \(keeper.holds("aaaaaaa1") ? "held" : "let go")")
            let untold = saved["agentResultsOnTheirWay"].flatMap { try? JSONDecoder().decode(AgentWatch.self, from: $0) }
            round.say("leftToTell", untold?.tasks.count ?? -1)
            guard let (open, free, other) = whileFull("aaaaaaa2") else { return round.say("place", "none") }
            let (unanswered, aside) = (ClaudeAgents.projectsRoot.appendingPathComponent("agent/aaaaaaa2.jsonl"), home.appendingPathComponent("aside"))
            try? FileManager.default.moveItem(at: unanswered, to: aside)
            free.set("A", round.ann)
            round.wait { for _ in 0..<3 { await open.look() } }
            round.say("whenNobodyCanTell", "\(free.text("A")): \(open.holds("aaaaaaa2") ? "held" : "let go")")
            try? FileManager.default.moveItem(at: aside, to: unanswered)
            round.wait { while free.text("A").isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            round.say("whenNotAnswered", free.text("A"))
            guard let (late, full, unreachable) = whileFull("aaaaaaa3"), install("#!/bin/sh\nexit 1\n") else { return round.say("place", "none") }
            now = Date().addingTimeInterval(25 * 3600)
            pollQuietly(unreachable)
            answer("aaaaaaa3")
            full.set("A", round.ann)
            round.wait { for _ in 0..<3 { await late.look() } }
            round.say("aDayLater", "\(full.text("A")): \(late.holds("aaaaaaa3") ? "held" : "let go")")
            withExtendedLifetime((monitor, other, unreachable)) {}
        }

        static func answeredAmongOthers() {
            let (round, other, id) = (AgentReturnRound.self, "aaaaaaa1", "aaaaaaa2")
            let (keeper, box) = keeperOfOneBox()
            guard let monitor = asked([other, id], with: keeper) else { return round.say("place", "none") }
            box.set("A", round.ann, text: "my own")
            say(id, "Which Friday?", turn: "t1", with: [AgentSession(id: other, sessionId: other, state: "working")])
            poll(monitor, untilTold: 1)
            round.say("whileTheBoxHoldsText", "\(titles): \(box.text("A"))")
            told = []
            end([(other, "done")], reply: "Lunch at noon.")
            say(id, "See you on Friday.", turn: "t2", state: "done", with: [AgentSession(id: other, sessionId: other, state: "done")])
            box.set("A", round.ann)
            poll(monitor, untilTold: 1)
            round.say("written", box.written)
            round.say("told", bodies)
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
            round.say("leadToChat", leadToChat)
            told = []
            let restarted = AgentMonitor(host: host, keeper: AgentReturnKeeper())
            countsSaved = false
            round.say("fewestSaved", fewestSaved)
            round.say("afterRestart", ids.filter { restarted.prompt(for: $0) != nil }.count)
            poll(restarted, untilTold: 2)
            round.say("toldAfterRestart", titles)
            round.say("leadToChatAfterRestart", leadToChat)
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
