import AllInOneIMETestSupport
import Foundation
import Testing

// 0.7.7: the start guide gets a permissions step. The acceptance tests, written from the spec by an author other than
// the implementation's (whose changes don't edit them).
//
// The start had three steps (#122): 1 switch to the input source, 2 connect an AI, 3 try one @. It has four now:
//   1 switch (unchanged), 2 "Permissions" (new), 3 connect an AI (the old 2), 4 try one @ (the old 3).
//
// The spec, as seen here:
//   - `StartModel.stepCount` is 4 (a `static let`); the header's dots and its "n / 4" go by it.
//   - `start(currentSourceID:)` begins on step 2 (Permissions) when our input source is selected already, else on 1;
//     `inputSourceChanged(to:)` moves 1 → 2.
//   - `permissionsDone()` (the step's Continue button) moves 2 → 3 and does nothing elsewhere. The step never moves on
//     by itself: its status is live and the user reads it. `signedIn()`, `aiReady(true)` and `later()` act on step 3
//     now (on to 4) and do nothing on step 2: a ready AI must not skip the permissions.
//   - `hasDefaultAction(step:)` is false only for step 4; `tryInput(...)` and the magic key's field are step 4's.
//   - A pure type in Sources/AllInOneIME/StartPermissions.swift:
//       enum StartPermission: CaseIterable { case accessibility, notifications }   // in that order
//           var isRequired: Bool                 // accessibility only
//           var title: String, purpose: String   // tr(...)
//       enum StartPermissionStatus: Equatable { case granted, notDetermined, denied }
//       enum StartPermissionAction: Equatable { case none, promptAndOpenSettings, request, openSettings }
//       StartPermissions.action(for:status:) -> StartPermissionAction
//           accessibility: granted → none, else → promptAndOpenSettings (AXIsProcessTrustedWithOptions's prompt, and
//           the Accessibility pane); notifications: granted → none, notDetermined → request
//           (UNUserNotificationCenter.requestAuthorization), denied → openSettings (the Notifications pane)
//       StartPermissions.settingsURL(for:) -> URL
//       StartPermissions.status(accessibilityTrusted:notifications:) -> [StartPermission: StartPermissionStatus]
//           (Accessibility has no "denied": not trusted is notDetermined)
//       StartPermissions.pollInterval: TimeInterval = 1   // the status looked at again about once a second
//   - The titles and purposes are in every language: the English isn't empty, the catalogs have a translation of each,
//     and the Simplified Chinese titles are macOS's own names for the panes, 辅助功能 and 通知.
//   - No new setting and no new @ command.
// Not seen here: the step as drawn, the real prompts and panes (nothing is asked of macOS: no prompt, no window), and
// the live re-check itself (only that the view goes by the contract's names, read from its source).
//
// The input method is an executable target that can't be imported: as StartWindowMacTests does it, Sources/AllInOneIME
// is compiled into a child with main.swift's dispatch (what follows `let arguments = …`) replaced by the harness below,
// which prints what the contract's names give. Until the contract exists the child doesn't compile (every test that
// asks it fails on that). Its home is a folder of the test's; offline, free, deterministic.

@Suite(.serialized)
struct StartPermissionsAcceptanceTests {
    typealias Child = StartPermissionsChild

    /// AllInOneIME's source ID (rule 3; `InputSourceRegistrar.sourceID` in the app).
    static let ours = "com.allinoneime.inputmethod.AllInOneIME"
    static let abc = "com.apple.keylayout.ABC"

    // MARK: - Four steps

    @Test func theStartHasFourSteps() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("STEPCOUNT") == "4", "\(report)")
    }

    /// "Dots and "n / 4" use it": the header counts `StartModel.stepCount`, not a three of its own.
    @Test func theHeaderCountsTheStepsTheModelHas() throws {
        let view = try Child.code("StartView.swift")
        #expect(view.contains("stepCount"), "StartView's dots and \"n / 4\" don't go by StartModel.stepCount")
        #expect(!view.contains("/ 3\""), "StartView still says \"n / 3\"")
        #expect(!view.contains("1...3"), "StartView still draws three dots")
    }

    // MARK: - Step 1 → 2, Permissions

    /// Shown with our input source selected already, the start begins on Permissions; with another, or none told, on 1.
    @Test func shownWithOurInputSourceTheStartBeginsOnPermissions() throws {
        let already = Child.Script([.start(Self.ours)])
        let others = [Child.Script([.start(Self.abc)]), Child.Script([.start(nil)])]
        let report = try Child.run([already] + others)
        #expect(report.steps(already) == [1, 2], "\(already): \(report)")
        for script in others {
            #expect(report.steps(script) == [1, 1], "\(script): \(report)")
        }
    }

    @Test func switchingToOurInputSourceMovesStepOneOnToPermissions() throws {
        let ours = Child.Script([.start(Self.abc), .source(Self.ours)])
        let other = Child.Script([.start(nil), .source(Self.abc), .source(nil)])
        let report = try Child.run([ours, other])
        #expect(report.steps(ours) == [1, 1, 2], "\(ours): \(report)")
        #expect(report.steps(other) == [1, 1, 1, 1], "\(other): \(report)")
    }

    // MARK: - Step 2 → 3: Continue, and nothing else

    /// Continue (`permissionsDone()`) moves Permissions on to connecting an AI, however step 2 was reached.
    @Test func continueMovesPermissionsOnToConnectingAnAI() throws {
        let shownThere = Child.Script([.start(Self.ours), .permissionsDone])
        let switched = Child.Script([.start(nil), .source(Self.ours), .permissionsDone])
        let report = try Child.run([shownThere, switched])
        #expect(report.steps(shownThere) == [1, 2, 3], "\(shownThere): \(report)")
        #expect(report.steps(switched) == [1, 1, 2, 3], "\(switched): \(report)")
    }

    /// "on step 2 -> step 3 (no-op elsewhere)": it skips neither step 1 nor connecting an AI, and step 4 stays.
    @Test func continueDoesNothingOnAnyOtherStep() throws {
        let atOne = Child.Script([.start(nil), .permissionsDone, .permissionsDone])
        let atThree = Child.Script([.start(Self.ours), .permissionsDone, .permissionsDone])
        let atFour = Child.Script([.start(Self.ours), .permissionsDone, .later, .permissionsDone])
        let report = try Child.run([atOne, atThree, atFour])
        #expect(report.steps(atOne) == [1, 1, 1, 1], "\(atOne): \(report)")
        #expect(report.steps(atThree) == [1, 2, 3, 3], "\(atThree): \(report)")
        #expect(report.steps(atFour) == [1, 2, 3, 4, 4], "\(atFour): \(report)")
    }

    /// "it never advances by itself": on Permissions, signing in, a ready AI or not, Later, a change of input source and
    /// the window becoming key (Accessibility allowed or not) all leave it there; Continue still moves on after them.
    @Test func thePermissionsStepNeverMovesOnByItself() throws {
        let moves: [Child.Step] = [.signedIn, .aiReady(true), .aiReady(false), .later, .source(Self.ours), .source(Self.abc),
                                   .source(nil), .becameKey(trusted: true), .becameKey(trusted: false), .typed]
        let script = Child.Script([.start(Self.ours)] + moves + [.permissionsDone])
        let report = try Child.run([script])
        let steps = try #require(report.steps(script), "\(script): \(report)")
        #expect(steps == [1] + Array(repeating: 2, count: moves.count + 1) + [3], "\(script): steps \(steps)")
    }

    /// "AI readiness must NOT skip the permissions step": a ready AI on step 1 or 2 moves nothing; once Continue is
    /// clicked, the same readiness moves step 3 on to 4.
    @Test func aReadyAIDoesNotSkipPermissions() throws {
        let atOne = Child.Script([.start(nil), .aiReady(true)])
        let atTwo = Child.Script([.start(Self.ours), .aiReady(true), .aiReady(true)])
        let through = Child.Script([.start(nil), .source(Self.ours), .aiReady(true), .permissionsDone, .aiReady(true)])
        let report = try Child.run([atOne, atTwo, through])
        #expect(report.steps(atOne) == [1, 1, 1], "\(atOne): \(report)")
        #expect(report.steps(atTwo) == [1, 2, 2, 2], "\(atTwo): \(report)")
        #expect(report.steps(through) == [1, 1, 2, 2, 3, 4], "\(through): \(report)")
    }

    // MARK: - Step 3 → 4

    /// "signedIn(), aiReady(true), later() act on step 3 now (move to 4)".
    @Test func signingInAReadyAIOrLaterMovesConnectingOnToTrying() throws {
        let scripts = [Child.Step.signedIn, .aiReady(true), .later].map { Child.Script([.start(Self.ours), .permissionsDone, $0]) }
        let report = try Child.run(scripts)
        for script in scripts {
            #expect(report.steps(script) == [1, 2, 3, 4], "\(script): \(report)")
        }
    }

    @Test func anAINotReadyKeepsConnecting() throws {
        let script = Child.Script([.start(Self.ours), .permissionsDone, .aiReady(false), .aiReady(false)])
        let report = try Child.run([script])
        #expect(report.steps(script) == [1, 2, 3, 3, 3], "\(script): \(report)")
    }

    /// Trying one @ is the last step: nothing moves it anywhere.
    @Test func tryingIsTheLastStep() throws {
        let moves: [Child.Step] = [.signedIn, .aiReady(true), .aiReady(false), .later, .permissionsDone, .source(Self.ours),
                                   .source(Self.abc)]
        let script = Child.Script([.start(Self.ours), .permissionsDone, .later] + moves)
        let report = try Child.run([script])
        #expect(report.steps(script) == [1, 2, 3] + Array(repeating: 4, count: moves.count + 1), "\(script): \(report)")
    }

    // MARK: - Return, and step 4's field

    /// Steps 1 to 3 have a button on Return (Permissions' Continue among them); step 4's Return is its field's.
    @Test func onlyTheTryStepHasNoDefaultAction() throws {
        let report = try Child.run(["facts"])
        for step in 1...3 {
            #expect(report.value("DEFAULT", String(step)) == "1", "step \(step): \(report)")
        }
        #expect(report.value("DEFAULT", "4") == "0", "step 4: \(report)")
    }

    /// The magic key goes into the field on step 4 (as keys with Accessibility, as text without), never on 1 to 3; an
    /// example's click on step 4 goes in too.
    @Test func theMagicKeyGoesIntoTheFieldOnlyOnStepFour() throws {
        let report = try Child.run(["facts"])
        for step in 1...3 {
            for trusted in ["1", "0"] {
                #expect(report.value("TRY", String(step), trusted, Child.none) == "none", "step \(step), trusted \(trusted): \(report)")
            }
        }
        #expect(report.value("TRY", "4", "1", Child.none) == "keys", "\(report)")
        #expect(report.value("TRY", "4", "0", Child.none) == "text", "\(report)")
        #expect(report.value("TRY", "4", "1", "safari") == "keys", "\(report)")
        #expect(report.value("TRY", "4", "0", "safari") == "text", "\(report)")
    }

    /// The window becoming key asks for the magic key only on step 4, until the field has had it.
    @Test func theWindowBecomingKeyAsksForTheMagicKeyOnlyOnStepFour() throws {
        let script = Child.Script([.start(Self.ours), .becameKey(trusted: true), .permissionsDone, .becameKey(trusted: true),
                                   .later, .becameKey(trusted: true), .becameKey(trusted: false), .typed,
                                   .becameKey(trusted: true)])
        let report = try Child.run([script])
        #expect(report.steps(script) == [1, 2, 2, 3, 3, 4, 4, 4, 4, 4], "\(script): \(report)")
        #expect(report.asks(script) == [0, 0, 0, 0, 0, 0, 1, 2, 2, 2], "\(script): \(report)")
    }

    // MARK: - The permissions

    @Test func thePermissionsAreAccessibilityThenNotifications() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("PERMISSIONS") == "accessibility,notifications", "\(report)")
    }

    /// "Accessibility is required, notifications optional ("not required")".
    @Test func onlyAccessibilityIsRequired() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("REQUIRED", "accessibility") == "1", "\(report)")
        #expect(report.value("REQUIRED", "notifications") == "0", "\(report)")
    }

    @Test func aGrantedPermissionAsksForNothing() throws {
        let report = try Child.run(["facts"])
        for permission in ["accessibility", "notifications"] {
            #expect(report.value("ACTION", permission, "granted") == "none", "\(permission): \(report)")
        }
    }

    /// Accessibility not allowed: macOS's prompt, and its pane opened. It has no "denied", so both other states do so.
    @Test func accessibilityNotAllowedPromptsAndOpensItsPane() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("ACTION", "accessibility", "notDetermined") == "promptAndOpenSettings", "\(report)")
        #expect(report.value("ACTION", "accessibility", "denied") == "promptAndOpenSettings", "\(report)")
    }

    /// Notifications never asked for: asked now (the system's own request); turned down: their pane, where only the user
    /// can turn them on.
    @Test func notificationsAreRequestedOnceAndOtherwiseTheirPaneOpens() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("ACTION", "notifications", "notDetermined") == "request", "\(report)")
        #expect(report.value("ACTION", "notifications", "denied") == "openSettings", "\(report)")
    }

    @Test func eachPermissionOpensItsOwnPane() throws {
        let report = try Child.run(["facts"])
        #expect(report.value("URL", "accessibility")
                == "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility", "\(report)")
        #expect(report.value("URL", "notifications")
                == "x-apple.systempreferences:com.apple.Notifications-Settings.extension", "\(report)")
    }

    /// Accessibility trusted is granted, else not determined (never denied); notifications are as told; both always.
    @Test func theStatusAsRead() throws {
        let report = try Child.run(["facts"])
        for notifications in ["granted", "notDetermined", "denied"] {
            for (trusted, accessibility) in [("1", "granted"), ("0", "notDetermined")] {
                let told = "\(trusted)/\(notifications): \(report)"
                #expect(report.value("STATUSCOUNT", trusted, notifications) == "2", "\(told)")
                #expect(report.value("STATUS", trusted, notifications, "accessibility") == accessibility, "\(told)")
                #expect(report.value("STATUS", trusted, notifications, "notifications") == notifications, "\(told)")
            }
        }
    }

    /// "live re-check about once a second".
    @Test func theStatusIsLookedAtAgainAboutOnceASecond() throws {
        let report = try Child.run(["facts"])
        let interval = try #require(report.value("POLL").flatMap(Double.init), "\(report)")
        #expect(interval == 1, "\(report)")
    }

    // MARK: - Their text

    @Test func eachPermissionHasATitleAndAPurposeInEnglish() throws {
        let report = try Child.run(["text en"])
        for permission in ["accessibility", "notifications"] {
            let title = try #require(report.text("TITLE", "en", permission), "\(permission): \(report)")
            let purpose = try #require(report.text("PURPOSE", "en", permission), "\(permission): \(report)")
            #expect(!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(permission): no title")
            #expect(!purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(permission): no purpose")
            #expect(title != purpose, "\(permission): \(title)")
            #expect(!Self.hasHan(title) && !Self.hasHan(purpose), "\(permission): not English: \(title) / \(purpose)")
        }
    }

    /// The Simplified Chinese titles are the panes' names in System Settings, 辅助功能 and 通知; the purposes are Chinese.
    @Test func theChineseTitlesAreThePanesNames() throws {
        let report = try Child.run(["text zh", "text en"])
        #expect(report.text("TITLE", "zh", "accessibility") == "辅助功能", "\(report)")
        #expect(report.text("TITLE", "zh", "notifications") == "通知", "\(report)")
        for permission in ["accessibility", "notifications"] {
            let purpose = try #require(report.text("PURPOSE", "zh", permission), "\(permission): \(report)")
            #expect(Self.hasHan(purpose), "\(permission): the purpose isn't Chinese: \(purpose)")
            #expect(purpose != report.text("PURPOSE", "en", permission), "\(permission): \(purpose)")
        }
    }

    /// Each text (its English the catalog's key, or a key of its own whose English it is) is in a catalog, the app's or
    /// the core's, in use, with its Chinese as `make strings` keeps it and a translation in every other language.
    @Test func theCatalogsHaveEachTextInEveryLanguage() throws {
        let report = try Child.run(["text en", "text zh"])
        for tag in ["TITLE", "PURPOSE"] {
            for permission in ["accessibility", "notifications"] {
                let english = try #require(report.text(tag, "en", permission), "\(tag) \(permission): \(report)")
                let chinese = try #require(report.text(tag, "zh", permission), "\(tag) \(permission): \(report)")
                let entries = try Self.catalogEntries(english)
                let entry = try #require(entries.first { $0["comment"] as? String == chinese } ?? entries.first,
                                         "\(tag) \(permission): \(english) is in no catalog")
                #expect(entry["comment"] as? String == chinese, "\(english): the catalog's Chinese isn't \(chinese)")
                #expect(entry["extractionState"] as? String != "stale", "\(english): stale in the catalog")
                for language in StringCatalogCheck.languages {
                    let unit = ((entry["localizations"] as? [String: Any])?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
                    let value = unit?["value"] as? String ?? ""
                    #expect(!value.isEmpty && unit?["state"] as? String == "translated", "\(english): no \(language) translation")
                }
            }
        }
    }

    // MARK: - The view goes by the contract

    /// The step's Continue calls `permissionsDone()`; what it shows and does goes by `StartPermissions` (the status read
    /// with `status(accessibilityTrusted:notifications:)` again every `pollInterval`, each button's `action(for:status:)`
    /// and `settingsURL(for:)`), in its own file.
    @Test func thePermissionsStepGoesByTheContract() throws {
        let file = StartPermissionsChild.sources.appendingPathComponent("StartPermissions.swift")
        #expect(FileManager.default.fileExists(atPath: file.path), "no Sources/AllInOneIME/StartPermissions.swift")
        let start = try Child.startCode()
        let all = try Child.allCode()
        #expect(all.contains(".permissionsDone()"), "nothing calls StartModel.permissionsDone()")
        for (name, qualified) in [("pollInterval", "StartPermissions.pollInterval"),
                                  ("status(accessibilityTrusted", "StartPermissions.status(accessibilityTrusted"),
                                  ("action(for", "StartPermissions.action(for"),
                                  ("settingsURL(for", "StartPermissions.settingsURL(for")] {
            // Its declaration and one use in the start's files, or a use elsewhere by its full name.
            let used = start.components(separatedBy: name).count - 1 >= 2 || all.contains(qualified)
            #expect(used, "the permissions step doesn't use \(qualified)")
        }
    }

    // MARK: - Helpers

    static func hasHan(_ text: String) -> Bool { text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } }

    /// The entries of the app's and the core's catalogs for `english`: under it as their key, or a key of their own whose
    /// English it is.
    static func catalogEntries(_ english: String) throws -> [[String: Any]] {
        var found: [[String: Any]] = []
        // The app's catalog, then the core's (in the core's checkout).
        for url in [StartPermissionsChild.repository.appendingPathComponent("Resources/Localizable.xcstrings"),
                    try CoreCheckout.file("Resources/Localizable.xcstrings")] {
            let path = url.path
            let data = try Data(contentsOf: url)
            let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any], "\(path)")
            let strings = try #require(catalog["strings"] as? [String: [String: Any]], "\(path)")
            for (key, entry) in strings {
                let unit = ((entry["localizations"] as? [String: Any])?["en"] as? [String: Any])?["stringUnit"] as? [String: Any]
                if key == english || unit?["value"] as? String == english { found.append(entry) }
            }
        }
        return found
    }
}

// MARK: - The child

enum StartPermissionsChild {
    /// What is done to a `StartModel`, in order: the window shown with an input source selected (`start`), the input
    /// source changed (`source`), Continue, signed in, the chosen AI ready or not, Later, the window becoming key with
    /// Accessibility allowed or not, the field having had its magic key. An ID of nil: none told.
    enum Step: CustomStringConvertible, Sendable {
        case start(String?), source(String?), permissionsDone, signedIn, aiReady(Bool), later, becameKey(trusted: Bool), typed

        var description: String {
            switch self {
            case let .start(id): return "start=" + (id ?? "nil")
            case let .source(id): return "source=" + (id ?? "nil")
            case .permissionsDone: return "permissionsDone"
            case .signedIn: return "signedIn"
            case let .aiReady(ready): return ready ? "aiReady" : "aiNotReady"
            case .later: return "later"
            case let .becameKey(trusted): return trusted ? "becameKey" : "becameKeyUntrusted"
            case .typed: return "typed"
            }
        }
    }

    /// A model made with our source ID and fresh defaults (a suite of its own in the test's home), then `steps`.
    struct Script: CustomStringConvertible, Sendable {
        var steps: [Step]
        init(_ steps: [Step]) { self.steps = steps }
        var argument: String { "script " + StartPermissionsAcceptanceTests.ours + " " + steps.map(\.description).joined(separator: " ") }
        var description: String { argument }
    }

    /// No example, as the child says it.
    static let none = "<none>"

    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        /// The model's step when made, then after each of the script's steps.
        func steps(_ script: Script) -> [Int]? { list("STEPS", script) }
        /// `triggerAsks` when made, then after each of the script's steps.
        func asks(_ script: Script) -> [Int]? { list("ASKS", script) }
        func list(_ tag: String, _ script: Script) -> [Int]? {
            value(tag, script.argument).map { $0.split(separator: ",").compactMap { Int($0) } }
        }
        /// A title or purpose (base64 in the child's output).
        func text(_ tag: String, _ language: String, _ permission: String) -> String? {
            value(tag, language, permission).flatMap { Data(base64Encoded: $0) }.map { String(decoding: $0, as: UTF8.self) }
        }
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    static let repository = StartWindowChild.repository
    static let sources = repository.appendingPathComponent("Sources/AllInOneIME")
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scripts: [Script]) throws -> Report { try run(scripts.map(\.argument)) }

    /// The child asked `arguments` ("facts", "text LANGUAGE", or scripts), what it printed read back.
    static func run(_ arguments: [String]) throws -> Report {
        let executable = try compiled.get()
        let result = try StartChildProcess.run(executable, arguments, timeout: 60)
        let report = Report(values: StartChildProcess.values(result.output), status: result.status, output: result.output)
        if result.status != 0 { throw StartWindowChild.Failure(description: "the child failed \(report)") }
        return report
    }

    /// A Swift source of Sources/AllInOneIME without its comments.
    static func code(_ name: String) throws -> String {
        try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    static func swiftFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }.sorted()
    }

    /// The start's sources (Start*.swift), without comments, as one text.
    static func startCode() throws -> String { try swiftFiles().filter { $0.hasPrefix("Start") }.map(code).joined(separator: "\n") }

    /// All of Sources/AllInOneIME, without comments, as one text.
    static func allCode() throws -> String { try swiftFiles().map(code).joined(separator: "\n") }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("startperm-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw StartWindowChild.Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("startperm")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            throw StartWindowChild.Failure(description: "compiling Sources/AllInOneIME with the permissions step's contract:\n\(swift.output)")
        }
        return executable
    }

    /// What follows main.swift's `let arguments = …` in the child. "facts": STEPCOUNT, DEFAULT (`hasDefaultAction` of
    /// steps 1 to 4), TRY (`tryInput` on each step, trusted or not, the magic key alone or an example, the window key,
    /// nothing typed yet), POLL, PERMISSIONS (`allCases`, in order), REQUIRED, URL, ACTION (each permission and status),
    /// STATUS and STATUSCOUNT (`status(accessibilityTrusted:notifications:)` for each). "text LANGUAGE": TITLE and
    /// PURPOSE of each permission in that interface language (base64). "script OURS STEP…": STEPS and ASKS. Only the
    /// contract's names are used, and its enums are named by comparison (not by how they print).
    static let harness = #"""

// MARK: - StartPermissionsAcceptanceTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's defaults: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        .hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the home isn't the test's: \(NSHomeDirectory())")
        exit(3)
    }
    func permissionName(_ permission: StartPermission) -> String {
        if permission == .accessibility { return "accessibility" }
        if permission == .notifications { return "notifications" }
        return "other"
    }
    func statusName(_ status: StartPermissionStatus) -> String {
        if status == .granted { return "granted" }
        if status == .notDetermined { return "notDetermined" }
        if status == .denied { return "denied" }
        return "other"
    }
    func actionName(_ action: StartPermissionAction) -> String {
        if action == StartPermissionAction.none { return "none" }
        if action == .promptAndOpenSettings { return "promptAndOpenSettings" }
        if action == .request { return "request" }
        if action == .openSettings { return "openSettings" }
        return "other"
    }
    let statuses: [StartPermissionStatus] = [.granted, .notDetermined, .denied]
    func base64(_ text: String) -> String { Data(text.utf8).base64EncodedString() }
    func id(_ text: Substring) -> String? { text == "nil" ? nil : String(text) }

    for argument in arguments {
        if argument == "facts" {
            print("STEPCOUNT\t\(StartModel.stepCount)")
            for step in 1...4 {
                print("DEFAULT\t\(step)\t\(StartModel.hasDefaultAction(step: step) ? 1 : 0)")
                for trusted in [true, false] {
                    for example in [nil, "safari"] as [String?] {
                        let input = StartModel.tryInput(example: example, step: step, windowIsKey: true, typed: false, trusted: trusted)
                        let said = input.map { $0 == .keys ? "keys" : "text" } ?? "none"
                        print("TRY\t\(step)\t\(trusted ? 1 : 0)\t\(example ?? "<none>")\t\(said)")
                    }
                }
            }
            let interval: TimeInterval = StartPermissions.pollInterval
            print("POLL\t\(interval)")
            print("PERMISSIONS\t\(StartPermission.allCases.map(permissionName).joined(separator: ","))")
            for permission in StartPermission.allCases {
                let name = permissionName(permission)
                let required: Bool = permission.isRequired
                let url: URL = StartPermissions.settingsURL(for: permission)
                print("REQUIRED\t\(name)\t\(required ? 1 : 0)")
                print("URL\t\(name)\t\(url.absoluteString)")
                for status in statuses {
                    let action: StartPermissionAction = StartPermissions.action(for: permission, status: status)
                    print("ACTION\t\(name)\t\(statusName(status))\t\(actionName(action))")
                }
            }
            for trusted in [true, false] {
                for notifications in statuses {
                    let read: [StartPermission: StartPermissionStatus]
                        = StartPermissions.status(accessibilityTrusted: trusted, notifications: notifications)
                    let key = "\(trusted ? 1 : 0)\t\(statusName(notifications))"
                    print("STATUSCOUNT\t\(key)\t\(read.count)")
                    for (permission, status) in read { print("STATUS\t\(key)\t\(permissionName(permission))\t\(statusName(status))") }
                }
            }
        } else if argument.hasPrefix("text ") {
            let language = String(argument.dropFirst("text ".count))
            UIText.choice = language
            for permission in StartPermission.allCases {
                let title: String = permission.title
                let purpose: String = permission.purpose
                print("TITLE\t\(language)\t\(permissionName(permission))\t\(base64(title))")
                print("PURPOSE\t\(language)\t\(permissionName(permission))\t\(base64(purpose))")
            }
        } else if argument.hasPrefix("script ") {
            let words = argument.split(separator: " ")
            let suite = URL(fileURLWithPath: home).appendingPathComponent("startperm-" + UUID().uuidString).path
            guard words.count >= 2, let defaults = UserDefaults(suiteName: suite) else {
                print("FAIL usage: script OURS STEP…, not \(argument)")
                exit(2)
            }
            let model = StartModel(defaults: defaults, ourSourceID: String(words[1]))
            var steps = [model.step]
            var asks = [model.triggerAsks]
            for word in words.dropFirst(2) {
                switch word {
                case "permissionsDone": model.permissionsDone()
                case "signedIn": model.signedIn()
                case "aiReady": model.aiReady(true)
                case "aiNotReady": model.aiReady(false)
                case "later": model.later()
                case "becameKey": model.windowBecameKey(trusted: true)
                case "becameKeyUntrusted": model.windowBecameKey(trusted: false)
                case "typed": model.triggerWasTyped()
                case _ where word.hasPrefix("start="): model.start(currentSourceID: id(word.dropFirst("start=".count)))
                case _ where word.hasPrefix("source="): model.inputSourceChanged(to: id(word.dropFirst("source=".count)))
                default:
                    print("FAIL no step \(word)")
                    exit(2)
                }
                steps.append(model.step)
                asks.append(model.triggerAsks)
            }
            print("STEPS\t\(argument)\t\(steps.map(String.init).joined(separator: ","))")
            print("ASKS\t\(argument)\t\(asks.map(String.init).joined(separator: ","))")
        } else {
            print("FAIL no such question: \(argument)")
            exit(2)
        }
    }
    fflush(stdout)
}
exit(0)
"""#
}
