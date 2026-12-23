import Foundation
import Testing

@Suite(.serialized)
struct AutomaticUpdateQuietAcceptanceTests {
    private static let quiet = Result { try ControllerOffMainChild.run("round-quiet") }

    private func expectAll(_ report: [String: String], _ names: [String], _ comment: Comment,
                           sourceLocation: SourceLocation = #_sourceLocation) {
        for name in names {
            #expect(report[name] == "true", "\(name): \(comment) \(report)", sourceLocation: sourceLocation)
        }
    }

    @Test func aKeyTypedInAnyInputSourceHoldsTheUpdateBackForTenMinutes() throws {
        expectAll(try Self.quiet.get(), ["key.none.quiet", "key.5.busy", "key.590.busy"], "a key just typed doesn't count")
        expectAll(try Self.quiet.get(), ["key.610.quiet", "key.90000.quiet"], "a key typed over ten minutes ago still counts")
    }

    @Test func theKeysAreThoseOfTheWholeSession() throws {
        expectAll(try Self.quiet.get(), ["key.session"], "the time since the last key isn't the session's")
    }

    @Test func translateAsYouTypeCountsAsComposingWhileItIsOn() throws {
        expectAll(try Self.quiet.get(), ["translate.on", "translate.onComposing", "translate.onBusy"], "translate mode doesn't count")
        expectAll(try Self.quiet.get(), ["translate.off", "translate.offNotComposing", "translate.offQuiet"], "translate mode still counts")
    }

    @Test func aHiddenAppCountsAsAnOpenWindowUntilItIsShown() throws {
        expectAll(try Self.quiet.get(), ["hidden.happened", "hidden.panelOpen", "hidden.busy"], "the hidden app doesn't count")
        expectAll(try Self.quiet.get(), ["shown.happened", "shown.noPanel", "shown.quiet"], "the app shown again still counts")
    }

    @Test func anAgentTaskCountsForADayWhileItIsNotWaiting() throws {
        let report = try ControllerOffMainChild.run("round-agent-rule")
        expectAll(report, ["none.idle", "new.runs", "almostADay.runs", "aDay.idle", "older.idle"], "the day is wrong")
        expectAll(report, ["waiting.idle", "waitingLong.idle"], "a task that waits for the user counts")
        expectAll(report, ["oldThenNew.runs", "newThenOld.runs", "waitingThenNew.runs", "oldAndWaiting.idle"],
                  "one task hides another")
    }

    @Test func theUpdateIsToldAboutARunningTaskButNotAboutALostOne() throws {
        expectAll(try ControllerOffMainChild.run("round-agent-new"), ["counts", "busy"], "a running task isn't told")
        expectAll(try ControllerOffMainChild.run("round-agent-old"), ["doesNotCount", "quiet"], "a lost task is still told")
    }

    static let harness = #"""

    @MainActor
    enum QuietRound {
        static let day: TimeInterval = 24 * 3600

        static func told() -> UpdateQuiet {
            guard let quiet = UpdateController.shared.automatic.quiet() else { exit(3) }
            return quiet
        }

        static func isQuiet() -> Bool { told().isQuiet(now: ProcessInfo.processInfo.systemUptime) }

        static func startQuiet() {
            let uptime = ProcessInfo.processInfo.systemUptime
            UpdateController.shared.activity = UpdateActivity(uptime: uptime - 90_000, asleep: UpdateController.timeAsleep())
            UpdateController.shared.lastKey = nil
            UpdateController.shared.secondsSinceAnyKey = { 90_000 }
        }

        static func run() {
            OffMain.say("key.session", keysOfTheSession())
            startQuiet()
            OffMain.say("key.none.quiet", isQuiet())
            for (seconds, quiet) in [(5, false), (590, false), (610, true), (90_000, true)] {
                UpdateController.shared.secondsSinceAnyKey = { TimeInterval(seconds) }
                OffMain.say("key.\(seconds).\(quiet ? "quiet" : "busy")", isQuiet() == quiet)
            }
            translate()
            hide()
        }

        static func keysOfTheSession() -> Bool {
            func session() -> TimeInterval { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) }
            let before = session(), told = UpdateController.shared.secondsSinceAnyKey(), after = session()
            return abs(told - before) < 2 || abs(told - after) < 2
        }

        static func translate() {
            var config = Config.default
            config.inputLanguages = [.chinese, .english]
            config.outputLanguages = [OutputLanguage("en"), OutputLanguage("ja")]
            TranslateModeShared.state.enter(last: nil, config: config)
            OffMain.say("translate.on", TranslateModeShared.state.isOn)
            OffMain.say("translate.onComposing", told().composing)
            OffMain.say("translate.onBusy", !isQuiet())
            TranslateModeShared.state.leave()
            OffMain.say("translate.off", !TranslateModeShared.state.isOn)
            OffMain.say("translate.offNotComposing", !told().composing)
            OffMain.say("translate.offQuiet", isQuiet())
        }

        static func hide() {
            NSApp.finishLaunching()
            NSApp.hide(nil)
            OffMain.say("hidden.happened", OffMain.pump(15) { NSApp.isHidden })
            OffMain.say("hidden.panelOpen", told().panelOpen)
            OffMain.say("hidden.busy", !isQuiet())
            NSApp.unhideWithoutActivation()
            OffMain.say("shown.happened", OffMain.pump(15) { !NSApp.isHidden })
            OffMain.say("shown.noPanel", !told().panelOpen)
            OffMain.say("shown.quiet", isQuiet())
        }

        static func task(_ age: TimeInterval, waiting: Bool = false, now: Date) -> AgentWatch.Task {
            var task = AgentWatch.Task(id: UUID().uuidString, prompt: "tidy", started: now.addingTimeInterval(-age))
            task.toldWaiting = waiting
            return task
        }

        static func agentRule() {
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            func runs(_ tasks: [AgentWatch.Task]) -> Bool {
                var watch = AgentWatch()
                tasks.forEach { watch.add($0) }
                return AgentMonitor.hasRunningTask(watch, now: now)
            }
            let new = task(60, now: now), old = task(2 * day, now: now), waiting = task(60, waiting: true, now: now)
            OffMain.say("none.idle", !runs([]))
            OffMain.say("new.runs", runs([new]))
            OffMain.say("almostADay.runs", runs([task(day - 1, now: now)]))
            OffMain.say("aDay.idle", !runs([task(day, now: now)]))
            OffMain.say("older.idle", !runs([old]))
            OffMain.say("waiting.idle", !runs([waiting]))
            OffMain.say("waitingLong.idle", !runs([task(day - 1, waiting: true, now: now)]))
            OffMain.say("oldThenNew.runs", runs([old, new]))
            OffMain.say("newThenOld.runs", runs([new, old]))
            OffMain.say("waitingThenNew.runs", runs([waiting, new]))
            OffMain.say("oldAndWaiting.idle", !runs([old, waiting]))
        }

        static func agentTold(hours: Double) {
            var watch = AgentWatch()
            watch.add(task(hours * 3600, now: Date()))
            guard let data = try? JSONEncoder().encode(watch) else { exit(3) }
            var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            arguments["agentWatch"] = data
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            startQuiet()
            let counts = told().agentRunning
            OffMain.say("counts", counts)
            OffMain.say("doesNotCount", !counts)
            OffMain.say("busy", !isQuiet())
            OffMain.say("quiet", isQuiet())
        }
    }
    """#
}
