import AllInOneIMETestSupport
import Foundation
import Testing

// The spec (0.7.6, the Slack draft): a draft kept for the field that lost the focus without a click (#180), Slack's
// message field left by ⌘-Tab, is dropped within 0.1 s ("the kept draft is dropped (another field took the focus)")
// wherever the app switched to has a text field of its own focused (TextEdit, a Chrome page's field, Slack's search).
// `DraftKeeper.watchFocus` reads the system-wide focused element, the other app's, and drops the draft as it differs
// from the draft's, which it always does. An element of ANOTHER process says nothing of the draft's field: the draft
// stays kept, hidden, and comes back in its own field (the same element), which `verify` already tells. Unchanged:
// another element of the SAME process drops it; where the process of either isn't told (nil), the elements are compared
// as before (one differing drops it); a key typed in the other app drops it. And the 0.12 s poll of a live draft's field
// (`DraftKeeper.watchField`) asks Accessibility nothing while the draft's app (its element's process) is not the
// frontmost app, and still ends the draft, as before, when its own app is in front and tells another of its fields.
//
// The ways run in children of their own, as KeptDraftAppSwitchAcceptanceTests' do: Sources/AllInOneIME compiled with
// main.swift's dispatch replaced, with KeptDraftControllerTests' and ControllerOffMainTests' harnesses (their fields,
// their controllers, `DraftKeeper.shared.readers` the child's own). Each app is a controller and a field of the child's
// own; nothing is typed into another app, the panel is drawn invisible. The poll's ways are a child apart: they tell
// which app is in front through `DraftKeeperReaders.frontmostProcess` (the fix's: the child's real frontmost app is
// whatever the Mac running the tests has in front), which the focus ways don't need.

@Suite(.serialized)
struct KeptDraftOtherAppFieldAcceptanceTests {
    static func run(_ way: String) throws -> [String: String] { try KeptDraftOtherAppFieldChild.run(way, in: .focus) }
    static func poll(_ way: String) throws -> [String: String] { try KeptDraftOtherAppFieldChild.run(way, in: .poll) }

    /// (a) ⌘-Tab from Slack's message field (element "A" of process 101) to an app whose own text field has the focus:
    /// Accessibility tells, after the settle, a text field of another process (202). The draft stays kept, hidden,
    /// nothing of it in the other field; back in its own field (the same element), it shows as it was. The app switched
    /// to activated after the field's end is told, or before it.
    @Test(arguments: ["after", "before"]) func anotherAppsTextFieldLeavesTheDraftKept(_ order: String) throws {
        let report = try Self.run("other-process-" + order)
        #expect(report["keptOnLeave"] == "true", "premise (the draft is kept as its field lost the focus): \(report)")
        #expect(report["keptAfterSettle"] == "true",
                "dropped once Accessibility told another app's text field has the focus (drops: \(report["drops"] ?? "?")): \(report)")
        #expect(report["panelInOther"] == "false" && report["otherComposing"] == "false" && report["otherTyped"] == "",
                "the draft showed in, or went into, the other app's field: \(report)")
        #expect(report["restored"] == "true" && report["input"] == "q",
                "back in its own field, the draft didn't show again (drops: \(report["drops"] ?? "?")): \(report)")
        #expect(report["typed"] == "", "the draft went into its field: \(report)")
    }

    /// (a) Kept through another app's text field, the draft still goes once a key is typed there: the key is typed as
    /// any, and the draft doesn't come back in its own field.
    @Test func aKeyTypedInAnotherAppsTextFieldStillDropsTheDraft() throws {
        let report = try Self.run("other-process-key")
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["keptAfterSettle"] == "true",
                "premise: dropped before the key, once Accessibility told another app's text field (drops: \(report["drops"] ?? "?")): \(report)")
        #expect(report["keptAfterKey"] == "false" && report["firstComposing"] == "false",
                "a key typed in another app's field and the draft is still kept: \(report)")
        #expect(report["otherTyped"] == "s" && report["otherComposing"] == "false", "\(report)")
        #expect(report["restored"] == "false" && report["typed"] == "", "\(report)")
    }

    /// (b) Another text field of the same app (another element, the same process: a second window's field) told after
    /// the settle: that field took the focus, the draft goes, and it doesn't come back in its own field.
    @Test func anotherFieldOfTheSameProcessDropsTheDraft() throws {
        let report = try Self.run("same-process")
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["keptAfterSettle"] == "false" && report["composingAfterSettle"] == "false",
                "another field of the same app has the focus and the draft is still kept: \(report)")
        #expect(report["panelInOther"] == "false" && report["otherComposing"] == "false" && report["otherTyped"] == "", "\(report)")
        #expect(report["restored"] == "false" && report["typed"] == "", "\(report)")
    }

    /// (c) The process not told (nil) of both elements, of the one told, or of the draft's: compared as before, another
    /// element drops the draft.
    @Test(arguments: ["nil-both", "nil-told", "nil-kept"]) func anUntoldProcessComparesTheElementsAsBefore(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["keptAfterSettle"] == "false" && report["composingAfterSettle"] == "false",
                "another element told, its process or the draft's not, and the draft is still kept: \(report)")
        #expect(report["restored"] == "false" && report["typed"] == "", "\(report)")
    }

    /// (d) A draft live in Slack's field (process 101), another app in front (202; its own field told meanwhile): the
    /// 0.12 s poll asks Accessibility nothing, and the draft stays live, nothing of it in its field.
    @Test func noAccessibilityReadWhileTheDraftsAppIsNotInFront() throws {
        let report = try Self.poll("poll-away")
        let (front, away) = (Int(report["readsInFront"] ?? "") ?? -1, Int(report["readsAway"] ?? "") ?? -1)
        #expect(front >= 2, "premise (the poll asks while the draft's app is in front): \(report)")
        #expect(away == 0, "the poll asked Accessibility \(away) times while another app was in front: \(report)")
        #expect(report["liveAway"] == "true" && report["typed"] == "",
                "the draft ended, or went in, while another app was in front: \(report)")
    }

    /// (d) Unchanged: the draft's app in front, another of its fields told (a page's script moved the focus, no click):
    /// the poll still ends the draft, nothing of it in.
    @Test func inFrontAnotherFieldOfTheDraftsAppStillEndsIt() throws {
        let report = try Self.poll("poll-front")
        #expect(report["liveBefore"] == "true", "premise: \(report)")
        #expect(report["liveAfterOtherField"] == "false", "another field of the draft's app in front and the draft is still live: \(report)")
        #expect(report["typed"] == "", "\(report)")
    }

    /// After KeptDraftControllerTests' harness, before ControllerOffMainTests' (whose dispatch, after this one's, is
    /// never reached): the focus ways.
    static let focusHarness = #"""

    import OSLog

    @MainActor
    enum OtherAppField {
        static var first: AllInOneIMEInputController { OffMain.controller }
        static var panel: Bool { CandidatePanel.shared.isShowing }
        static let (slack, other): (pid_t, pid_t) = (101, 202)

        /// What the log says of each kept draft dropped, in this run, oldest first: their reasons.
        static func drops() -> String {
            guard let store = try? OSLogStore(scope: .currentProcessIdentifier),
                  let entries = try? store.getEntries(matching: NSPredicate(format: "subsystem == %@", "com.allinoneime.inputmethod.AllInOneIME"))
            else { return "the log can't be read" }
            let said = entries.compactMap { ($0 as? OSLogEntryLog)?.composedMessage }.filter { $0.hasPrefix("the kept draft is dropped") }
            return said.isEmpty ? "none" : said.joined(separator: "; ")
        }

        /// "@q" typed into Slack's field (element "A" of `kept`); another app's controller and field, Accessibility telling
        /// `told` (element, process) once it is activated, after the first field's end is told or `before` it.
        static func away(kept: pid_t?, told: (String, pid_t?), before: Bool = false)
            -> (field: OffMainField, other: AllInOneIMEInputController, otherField: OffMainField) {
            KeptDrafts.make()
            KeptDrafts.element.set("A", process: kept)
            let field = OffMainField()
            field.app = "com.tinyspeck.slackmacgap"
            KeptDrafts.draft(in: field)
            if !before { first.deactivateServer(field) }
            let other = KeptDrafts.second()
            let otherField = OffMainField()
            otherField.app = "com.example.editor"
            KeptDrafts.element.set(told.0, process: told.1)
            other.activateServer(otherField)
            if before { first.deactivateServer(field) }
            OffMain.say("keptOnLeave", first.session.keepsDraft)
            OffMain.pump(0.3)
            OffMain.say("keptAfterSettle", first.session.keepsDraft)
            OffMain.say("composingAfterSettle", first.composer.isComposing)
            OffMain.say("panelInOther", panel)
            return (field, other, otherField)
        }

        /// The other app left, and back in Slack's field (the same element, `kept`'s): what shows then.
        static func back(to field: OffMainField, kept: pid_t?, from other: AllInOneIMEInputController, _ otherField: OffMainField) {
            OffMain.say("otherComposing", other.composer.isComposing)
            OffMain.say("otherTyped", otherField.document)
            other.deactivateServer(otherField)
            KeptDrafts.element.set("A", process: kept)
            first.activateServer(field)
            OffMain.pump(0.3)
            OffMain.say("restored", KeptDrafts.restored)
            OffMain.say("input", first.session.panelModel().input?.text ?? "")
            OffMain.say("typed", field.document)
            OffMain.say("drops", drops())
        }

        static func switched(kept: pid_t?, told: (String, pid_t?), before: Bool = false) {
            let (field, other, otherField) = away(kept: kept, told: told, before: before)
            back(to: field, kept: kept, from: other, otherField)
        }

        static func key() {
            let (field, other, otherField) = away(kept: slack, told: ("B", OtherAppField.other))
            KeptDrafts.press("s", code: 1, on: other, into: otherField)
            OffMain.pump(0.1)
            OffMain.say("keptAfterKey", first.session.keepsDraft)
            OffMain.say("firstComposing", first.composer.isComposing)
            back(to: field, kept: slack, from: other, otherField)
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "other-process-after": switched(kept: slack, told: ("B", other))
            case "other-process-before": switched(kept: slack, told: ("B", other), before: true)
            case "other-process-key": key()
            case "same-process": switched(kept: slack, told: ("B", slack))
            case "nil-both": switched(kept: nil, told: ("B", nil))
            case "nil-told": switched(kept: slack, told: ("B", nil))
            case "nil-kept": switched(kept: nil, told: ("B", other))
            default: return false
            }
            return true
        }
    }

    MainActor.assumeIsolated {
        guard OtherAppField.run(arguments.first ?? "") else {
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#

    /// The poll's ways, in the same place as `focusHarness`: which app is in front is the child's own
    /// (`readers.frontmostProcess`), and each Accessibility read is counted.
    static let pollHarness = #"""

    /// The process the child tells is the frontmost app's (any thread).
    final class OtherAppFront: @unchecked Sendable {
        private let lock = NSLock()
        private var process: pid_t?
        func set(_ process: pid_t?) { lock.withLock { self.process = process } }
        var pid: pid_t? { lock.withLock { process } }
    }

    @MainActor
    enum OtherAppPoll {
        static let front = OtherAppFront()
        static let reads = OffMainCount()
        static let (slack, other): (pid_t, pid_t) = (101, 202)
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var live: Bool { controller.composer.isComposing && CandidatePanel.shared.isShowing && !controller.session.keepsDraft }

        /// "@q" live in Slack's field (element "A" of process 101, in front), its field watched a while.
        static func started() -> OffMainField {
            KeptDrafts.make()
            let keeper = DraftKeeper.shared
            front.set(slack)
            keeper.readers.frontmostProcess = { OtherAppPoll.front.pid }
            keeper.readers.identity = {
                OtherAppPoll.reads.add("identity")
                return KeptDrafts.element.identity
            }
            KeptDrafts.element.set("A", process: slack)
            let field = OffMainField()
            field.app = "com.tinyspeck.slackmacgap"
            KeptDrafts.draft(in: field)
            OffMain.pump(0.4)
            return field
        }

        /// Another app in front with the draft live (a panel over Slack, an app switched to before Slack's field is told
        /// it lost the focus), its own field told: how often Accessibility is asked meanwhile.
        static func away() {
            let field = started()
            OffMain.say("readsInFront", reads.get("identity"))
            front.set(other)
            KeptDrafts.element.set("B", process: other)
            OffMain.pump(0.1)  // a read asked before another app was in front comes in
            let before = reads.get("identity")
            OffMain.pump(0.8)
            OffMain.say("readsAway", reads.get("identity") - before)
            OffMain.say("liveAway", live)
            OffMain.say("typed", field.document)
        }

        /// Slack in front, another of its fields told: the draft ends.
        static func inFront() {
            let field = started()
            OffMain.say("liveBefore", live)
            KeptDrafts.element.set("B", process: slack)
            OffMain.pump(1) { !controller.composer.isComposing && !CandidatePanel.shared.isShowing }
            OffMain.say("liveAfterOtherField", controller.composer.isComposing || CandidatePanel.shared.isShowing)
            OffMain.say("typed", field.document)
        }
    }

    MainActor.assumeIsolated {
        switch arguments.first {
        case "poll-away": OtherAppPoll.away()
        case "poll-front": OtherAppPoll.inFront()
        default:
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#
}

/// The children this suite's ways run in: each compiled once, run once for each of its ways.
enum KeptDraftOtherAppFieldChild {
    struct Failure: Error, CustomStringConvertible { var description: String }
    enum Kind { case focus, poll }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let focus: Result<URL, Error> = Result { try compile(KeptDraftOtherAppFieldAcceptanceTests.focusHarness, named: "otherappfield") }
    static let poll: Result<URL, Error> = Result { try compile(KeptDraftOtherAppFieldAcceptanceTests.pollHarness, named: "otherapppoll") }

    /// The child run in `way`: its "REPORT key=value" lines.
    static func run(_ way: String, in kind: Kind) throws -> [String: String] {
        let result = try launch(kind == .focus ? focus.get() : poll.get(), way)
        guard result.status == 0 else { throw Failure(description: "the child (\(way)) failed (\(result.status)):\n\(result.output)") }
        var report: [String: String] = [:]
        for line in result.output.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            report[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        guard !report.isEmpty else { throw Failure(description: "the child (\(way)) reported nothing:\n\(result.output)") }
        return report
    }

    static func launch(_ executable: URL, _ way: String) throws -> (status: Int32, output: String) {
        let home = TestScratch.temporary("otherappfield-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        let log = TestScratch.temporary("otherappfield-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 90 s:\n\((try? String(contentsOf: log, encoding: .utf8)) ?? "")")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return (process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus, output)
    }

    /// main.swift up to its dispatch, then KeptDraftControllerTests' harness, `harness` (with its dispatch) and
    /// ControllerOffMainTests' (the fields and the controller's set-up they share).
    static func compile(_ harness: String, named name: String) throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("\(name)-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let harnesses = KeptDraftControllerTests.harness + harness + ControllerOffMainChild.harness
        try (String(main[..<cut.upperBound]) + harnesses).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent(name)
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n" + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }
}
