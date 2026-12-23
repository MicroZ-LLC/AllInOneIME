import Foundation
import Testing

@Suite(.serialized)
struct ScriptResultsAcceptanceTests {
    private static let keep = Result { try ControllerOffMainChild.run("round-results-keep") }

    private func expectAll(_ report: [String: String], _ names: [String], _ comment: Comment,
                           sourceLocation: SourceLocation = #_sourceLocation) {
        for name in names {
            #expect(report[name] == "true", "\(name): \(comment) \(report)", sourceLocation: sourceLocation)
        }
    }

    @Test func theNotificationGetsTheFinishedRunAndAFileOfItsOwn() throws {
        let report = try ControllerOffMainChild.run("round-results-run")
        expectAll(report, ["ended", "once", "sameRun", "sameCommand", "output", "outcome"], "notify didn't get the run")
        expectAll(report, ["plainName", "stable", "otherIDs", "otherCommands", "laterProcess"], "two runs share a file")
    }

    @Test func everyFinishedBackgroundRunIsKept() throws {
        expectAll(try Self.keep.get(), ["real.ended", "real.output", "real.failedAfterOutput"], "a real run's result is wrong")
        expectAll(try Self.keep.get(), ["output", "error", "both"], "a finished run's result is wrong")
    }

    @Test func aRunGoingOnOrInTheForegroundIsNotKept() throws {
        expectAll(try Self.keep.get(), ["real.runningGoesOn", "real.onlyFinished", "onlyFinishedBackground"], "a file too many")
    }

    @Test func aLaterProcessOpensTheKeptFileOnce() throws {
        let report = try ControllerOffMainChild.run("round-results-open")
        expectAll(report, ["kept", "opensThatFile", "bytesStay"], "the kept file isn't opened")
        expectAll(report, ["missingOpensNothing"], "a name without a file opened something")
        expectAll(report, ["outsideExists", "outsideNotOpened"], "a file outside the folder was opened")
    }

    @Test func aNameOfOnlyDotsNeverOpensAFolderOutside() throws {
        let report = try ControllerOffMainChild.run("round-results-dots")
        #expect(report["opened"] == "none", "\(report)")
    }

    @Test func theSameProcessOpensTheNewestOutputInMemory() throws {
        expectAll(try ControllerOffMainChild.run("round-results-memory"),
                  ["halfway", "halfwayOpened", "ended", "newest", "newestOverAnOlderFile", "sameFile"], "an older output was opened")
    }

    @Test func resultsOlderThanSevenDaysAreRemoved() throws {
        expectAll(try ControllerOffMainChild.run("round-results-age"),
                  ["older.removed", "muchOlder.removed", "younger.stays", "today.stays", "new.kept"], "the seven days are wrong")
    }

    static let harness = #"""

    @MainActor
    enum ResultsRound {
        typealias Run = ScriptTasks.Run

        @MainActor
        final class Rig {
            let tasks = ScriptTasks()
            var opened: [URL] = []
            var notified: [(run: Run, body: String)] = []

            init(_ folder: URL) {
                tasks.resultsFolder = folder
                tasks.askToNotify = {}
                tasks.notify = { [weak self] run, _, body in self?.notified.append((run, body)) }
                tasks.open = { [weak self] url in self?.opened.append(url) }
            }

            func start(_ name: String, _ shell: String, detached: Bool = true) -> Int {
                guard let id = tasks.start(command(name, shell), arguments: [], environment: ["PATH": "/usr/bin:/bin"],
                                           detached: detached, handler: nil) else { exit(3) }
                return id
            }

            func text(_ id: Int) -> String? { tasks.runs.first { $0.id == id }?.output?.copyText }
            func ended(_ count: Int) -> Bool { OffMain.pump(15) { notified.count >= count } }
        }

        static func newFolder() -> URL { UpdateRound.home.appendingPathComponent("kept-\(UUID().uuidString)/results") }

        static func command(_ name: String, _ shell: String = "true") -> ScriptCommand {
            ScriptCommand(id: "round.\(name)", file: UpdateRound.home.appendingPathComponent(name), name: name, input: .none,
                          background: true, directory: UpdateRound.home, launch: ["/bin/sh", "-c", shell])
        }

        static func sample(_ id: Int, _ name: String, _ output: String?, _ outcome: Run.Outcome, detached: Bool = true,
                           started: Date = Date()) -> Run {
            Run(id: id, command: command(name), started: started, outcome: outcome, output: output.map { .text($0) }, detached: detached)
        }

        static func names(_ folder: URL) -> Set<String> {
            Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        }

        static func read(_ folder: URL, _ name: String) -> String? {
            try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        }

        static func put(_ text: String, at url: URL, age: TimeInterval = 0) {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url)
                try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: url.path)
            } catch { exit(3) }
        }

        static func same(_ url: URL?, _ other: URL) -> Bool { url?.standardizedFileURL.path == other.standardizedFileURL.path }

        static func printing(_ word: String, until gate: URL) -> String {
            "i=0; while [ ! -e '\(gate.path)' ] && [ $i -lt 600 ]; do echo \(word); sleep 0.1; i=$((i+1)); done"
        }

        static func finishedRun() {
            let rig = Rig(newFolder())
            let id = rig.start("greet", "printf 'hello'")
            OffMain.say("ended", rig.ended(1))
            OffMain.pump(0.3)
            OffMain.say("once", rig.notified.count == 1)
            guard let run = rig.notified.first?.run else { exit(3) }
            OffMain.say("sameRun", run.id == id && run.detached)
            OffMain.say("sameCommand", run.command.id == "round.greet")
            OffMain.say("output", run.output?.copyText == "hello")
            OffMain.say("outcome", run.outcome == .done)
            OffMain.say("plainName", !run.resultFile.isEmpty && (run.resultFile as NSString).lastPathComponent == run.resultFile)
            let started = run.started
            func file(_ id: Int, _ name: String, after: TimeInterval) -> String {
                sample(id, name, "hello", .done, started: started.addingTimeInterval(after)).resultFile
            }
            OffMain.say("stable", file(id, "greet", after: 0) == run.resultFile)
            OffMain.say("otherIDs", Set((1...50).map { file($0, "greet", after: 0) }).count == 50)
            OffMain.say("otherCommands", file(id, "greet", after: 0) != file(id, "other", after: 0))
            OffMain.say("laterProcess", Set([0, 1, 60, 3600, 86_400].map { file(id, "greet", after: $0) }).count == 5)
        }

        static func keep() {
            keepRealRuns()
            let folder = newFolder(), rig = Rig(folder)
            let runs = [sample(1, "output", "all good", .done), sample(2, "error", nil, .failed("no network")),
                        sample(3, "both", "half", .failed("then it broke")), sample(4, "going", "so far", .running),
                        sample(5, "front", "shown", .done, detached: false)]
            rig.tasks.showSamples(runs)
            rig.tasks.keepResults()()
            OffMain.say("output", read(folder, runs[0].resultFile) == "all good")
            OffMain.say("error", read(folder, runs[1].resultFile) == "no network")
            OffMain.say("both", read(folder, runs[2].resultFile) == "half\n\nthen it broke")
            OffMain.say("onlyFinishedBackground", names(folder) == Set(runs[0...2].map(\.resultFile)))
        }

        static func keepRealRuns() {
            let folder = newFolder(), rig = Rig(folder)
            let gate = UpdateRound.home.appendingPathComponent("gate"), never = UpdateRound.home.appendingPathComponent("never")
            _ = rig.start("good", "printf 'one\\ntwo'")
            let bad = rig.start("bad", "\(printing("half", until: gate)); echo broken >&2; exit 3")
            let going = rig.start("going", printing("started", until: never))
            let front = rig.start("front", printing("front", until: never), detached: false)
            guard OffMain.pump(15, until: { rig.text(bad) != nil && rig.text(going) != nil && rig.text(front) != nil }) else { exit(3) }
            put("", at: gate)
            OffMain.say("real.ended", rig.ended(2))
            rig.tasks.keepResults()()
            OffMain.say("real.runningGoesOn", rig.tasks.runs.contains { $0.id == going && $0.outcome == .running })
            let (good, failed) = (rig.notified.first { $0.run.command.name == "good" }, rig.notified.first { $0.run.id == bad })
            guard let good, let failed else { exit(3) }
            OffMain.say("real.output", read(folder, good.run.resultFile) == "one\ntwo")
            let wanted = (failed.run.output?.copyText ?? "?") + "\n\n" + failed.body
            OffMain.say("real.failedAfterOutput", wanted.hasPrefix("half") && !failed.body.isEmpty
                        && read(folder, failed.run.resultFile) == wanted)
            OffMain.say("real.onlyFinished", names(folder) == [good.run.resultFile, failed.run.resultFile])
            [going, front].forEach(rig.tasks.cancel)
            OffMain.pump(0.3)
            CommandRunner.stopAll()
        }

        static func openLater() {
            let folder = newFolder(), before = Rig(folder)
            let runs = [sample(1, "greet", "hello", .done), sample(2, "greet", "again", .done)]
            before.tasks.showSamples(runs)
            before.tasks.keepResults()()
            OffMain.say("kept", names(folder) == Set(runs.map(\.resultFile)))
            let later = Rig(folder)
            later.tasks.openResult(file: runs[0].resultFile)
            OffMain.say("opensThatFile", later.opened.count == 1 && same(later.opened.first, folder.appendingPathComponent(runs[0].resultFile)))
            OffMain.say("bytesStay", read(folder, runs[0].resultFile) == "hello")
            later.opened = []
            later.tasks.openResult(file: "greet-1-1.txt")
            OffMain.say("missingOpensNothing", later.opened.isEmpty)
            outside(folder, later)
        }

        static func outside(_ folder: URL, _ rig: Rig) {
            let secret = folder.deletingLastPathComponent().appendingPathComponent("secret.txt")
            put("secret", at: secret)
            put("secret", at: folder.appendingPathComponent("inner/deep.txt"))
            let names = ["../secret.txt", "./../secret.txt", "inner/../../secret.txt", "../results/../secret.txt", secret.path]
            OffMain.say("outsideExists", names.dropLast().allSatisfy {
                FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
            })
            rig.opened = []
            names.forEach { rig.tasks.openResult(file: $0) }
            OffMain.say("outsideNotOpened", rig.opened.isEmpty)
        }

        static func openDots() {
            let folder = newFolder(), rig = Rig(folder)
            put("kept", at: folder.appendingPathComponent("kept.txt"))
            ["../", "..", "../..", "kept/.."].forEach { rig.tasks.openResult(file: $0) }
            let outside = rig.opened.map(\.standardizedFileURL.path).filter { !$0.hasPrefix(folder.standardizedFileURL.path + "/") }
            OffMain.say("opened", outside.isEmpty ? "none" : outside.map { ($0 as NSString).lastPathComponent }.joined(separator: ","))
        }

        static func openFromMemory() {
            let folder = newFolder(), rig = Rig(folder), gate = UpdateRound.home.appendingPathComponent("gate")
            let id = rig.start("count", "\(printing("one", until: gate)); echo two")
            OffMain.say("halfway", OffMain.pump(15) { rig.text(id)?.contains("one") == true })
            guard let name = rig.tasks.runs.first(where: { $0.id == id })?.resultFile else { exit(3) }
            rig.tasks.openResult(file: name)
            let first = rig.opened.first
            OffMain.say("halfwayOpened", rig.opened.count == 1 && read(folder, name)?.contains("two") == false)
            put("", at: gate)
            OffMain.say("ended", rig.ended(1))
            rig.tasks.openResult(file: name)
            let newest = rig.text(id) ?? ""
            OffMain.say("newest", newest.contains("one") && newest.contains("two") && read(folder, name) == newest)
            put("an older output", at: folder.appendingPathComponent(name))
            rig.tasks.openResult(file: name)
            OffMain.say("newestOverAnOlderFile", read(folder, name) == newest)
            OffMain.say("sameFile", rig.opened.count == 3 && rig.opened.allSatisfy { $0 == first }
                        && same(first, folder.appendingPathComponent(name)))
        }

        static func age() {
            let folder = newFolder(), rig = Rig(folder), day: TimeInterval = 24 * 3600
            let ages = ["older": 7 * day + 600, "muchOlder": 60 * day, "younger": 7 * day - 600, "today": 0]
            for (name, age) in ages { put("bytes of \(name)", at: folder.appendingPathComponent("\(name).txt"), age: age) }
            let run = sample(1, "new", "new output", .done)
            rig.tasks.showSamples([run])
            rig.tasks.keepResults()()
            for name in ["older", "muchOlder"] { OffMain.say("\(name).removed", !names(folder).contains("\(name).txt")) }
            for name in ["younger", "today"] { OffMain.say("\(name).stays", read(folder, "\(name).txt") == "bytes of \(name)") }
            OffMain.say("new.kept", read(folder, run.resultFile) == "new output")
        }
    }
    """#
}
