import AllInOneIMETestSupport
import Foundation
import Testing

// 0.7.6 bug (the on-screen check): a live draft follows the focus into another field. Google Chrome, a page with two
// text fields A and B: `nihao` typed in A (the panel shows the pinyin), then B focused with no real mouse event (an AX
// press, `focus()`, a script). Chrome keeps one IMK client for every field of a page, so no `deactivateServer` and no
// `activateServer` come, and the global mouse monitor sees no click: the panel stays, and Space puts 你好 into B.
//
// As the spec has it (0.7.6's CHANGELOG: a draft never shows in or goes into another field): while a draft is live
// (pinyin composed, or a command's draft with its panel) in an app that tells its fields, the focused element
// Accessibility tells (`DraftKeeper.readers.identity`, a `FieldIdentity`) becoming a different element than the one the
// draft was started in ends the draft as a click (`pointerDown`) does: what is composed and not confirmed goes, nothing
// of it in, the panel hidden; before a key a person types next (here within a second) can act on it in the new
// field. No element told (nil: WeChat, which tells no field; Accessibility not allowed; a page whose focus is no text
// element), then or now, changes nothing: WeChat's drafts still survive ⌘Tab and come back in the chat box. A real
// click still ends the draft as before; the self-test's fields (`clientOverride`) are never asked of Accessibility; a
// draft kept for a field that lost the focus (`deactivateServer`) is left to its own path; once the draft ends, nothing
// more is asked of Accessibility for it.
//
// The ways run in a child of their own: Sources/AllInOneIME compiled with main.swift's dispatch replaced, as
// ControllerOffMainTests does it, with that suite's harness and KeptDraftControllerTests' (their fields, their
// controllers, the Mac's answers replaced: `DraftKeeper.shared.readers`, the element told counted here) and this
// one's ways. The page is one field object of the child's own (one IMK client for A and B, as Chrome's); which of its
// fields has the focus is what the child's Accessibility tells ("A", "B", or none). Pinyin is typed with a stand-in for
// librime (`FieldChangeEngine`: `nihao` → 你好, `wo` → 我); nothing is typed into another app, the panel is drawn
// invisible, no AI is asked.

@Suite(.serialized)
struct FieldChangeEndsDraftAcceptanceTests {
    static func run(_ way: String) throws -> [String: String] { try FieldChangeEndsDraftChild.run(way) }

    /// The report's case and the @ list's: in Chrome (and in a native app's window, whose text fields share one
    /// controller too) the focus moves from A to B with nothing told but Accessibility's focused element. The draft
    /// ends (not kept for later), the panel goes, nothing of it is in the field; the key that would have put it in
    /// (Space on the pinyin, → on the @ list's typed text) puts nothing of it into B.
    @Test(arguments: [("pinyin", "com.google.Chrome"), ("command", "com.google.Chrome"),
                      ("pinyin", "com.apple.TextEdit"), ("command", "com.apple.TextEdit")])
    func anotherFieldFocusedWithoutAClickEndsTheDraft(_ kind: String, _ app: String) throws {
        let report = try Self.run("change:\(kind):\(app)")
        #expect(report["composingInA"] == "true" && report["panelInA"] == "true", "premise (the draft is live in A): \(report)")
        #expect(report["composing"] == "false" && report["panel"] == "false" && report["kept"] == "false",
                "the focus is in field B and the draft from A is still live there: \(report)")
        #expect(report["typedBeforeKey"] == "", "the draft went into a field as it ended: \(report)")
        let typed = report["typed"] ?? "?"
        if kind == "pinyin" {
            #expect(!typed.contains("你好") && typed.trimmingCharacters(in: .whitespaces).isEmpty,
                    "Space put the draft from A into B (B holds \"\(typed)\"): \(report)")
        } else {
            #expect(typed == "", "→ put the @ list's text from A into B (B holds \"\(typed)\"): \(report)")
        }
        #expect(report["composingAfterKey"] == "false" && report["panelAfterKey"] == "false", "\(report)")
    }

    /// Must stay: the focus still in A (Accessibility telling the same element, each answer a new but equal value):
    /// the draft stays live, and the key puts it in as before.
    @Test(arguments: ["pinyin", "command"]) func theSameFieldKeepsTheDraft(_ kind: String) throws {
        let report = try Self.run("same:\(kind):com.google.Chrome")
        #expect(report["composingInA"] == "true" && report["panelInA"] == "true", "premise: \(report)")
        #expect(report["composing"] == "true" && report["panel"] == "true" && report["typedBeforeKey"] == "",
                "the draft ended with the focus still in its field: \(report)")
        if kind == "pinyin" {
            #expect(report["typed"] == "你好", "Space on 你好 in its own field: \(report)")
        } else {
            #expect(report["typed"] == "@q", "→ on the @ list puts in what was typed, as typed: \(report)")
        }
    }

    /// Nil identity changes nothing: WeChat (it tells no field, Accessibility allowed) all along; a field told when the
    /// draft started and none now (a page whose focus is no text element); none told when it started (Accessibility not
    /// allowed then) and a field now. The draft stays live, and Space puts 你好 in.
    @Test(arguments: ["wechat", "to-none", "from-none"]) func noElementToldChangesNothing(_ way: String) throws {
        let report = try Self.run("none:\(way)")
        #expect(report["composingInA"] == "true" && report["panelInA"] == "true", "premise: \(report)")
        #expect(report["composing"] == "true" && report["panel"] == "true",
                "the draft ended where Accessibility told no element (then or now): \(report)")
        #expect(report["typed"] == "你好", "\(report)")
    }

    /// Must stay: a WeChat draft survives ⌘Tab (its field left: kept) and shows again back in the chat box, nothing of
    /// it typed meanwhile; Space then puts it in.
    @Test func aWeChatDraftStillSurvivesCommandTab() throws {
        let report = try Self.run("wechat-away")
        #expect(report["keptOnLeave"] == "true" && report["keptWhileAway"] == "true", "\(report)")
        #expect(report["restored"] == "true" && report["typedBack"] == "", "back in the chat box: \(report)")
        #expect(report["typed"] == "你好", "\(report)")
    }

    /// Must stay: a draft kept for the field that lost the focus (`deactivateServer`) is the kept-draft path's: another
    /// element told while it is kept (with no other controller activated) doesn't end it, and back in its field (the
    /// same element, the caret where it was) it shows again.
    @Test func aKeptDraftIsLeftToItsOwnPath() throws {
        let report = try Self.run("kept")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        #expect(report["keptWhileAway"] == "true", "the kept draft went while its field had no focus: \(report)")
        #expect(report["restored"] == "true" && report["typedBack"] == "", "back in its field: \(report)")
        #expect(report["typed"] == "你好", "\(report)")
    }

    /// Must stay: a real click (the global mouse monitor's `pointerDown`) ends the draft as in 0.7.5: the pinyin goes,
    /// nothing of it in, the panel hidden.
    @Test func aClickStillEndsTheDraftAsBefore() throws {
        let report = try Self.run("click")
        #expect(report["composingInA"] == "true", "premise: \(report)")
        #expect(report["composing"] == "false" && report["panel"] == "false" && report["typed"] == "", "\(report)")
    }

    /// The self-test's fields (`clientOverride`) are never asked of Accessibility (it would read the user's own
    /// frontmost app): another element told there leaves the draft live.
    @Test func theSelfTestsFieldsAreLeftAlone() throws {
        let report = try Self.run("selftest")
        #expect(report["composingInA"] == "true", "premise: \(report)")
        #expect(report["reads"] == "0", "Accessibility was asked for a self-test field's draft: \(report)")
        #expect(report["composing"] == "true" && report["typed"] == "你好", "\(report)")
    }

    /// Once the draft ends (Esc, Space putting it in, or the field change itself), nothing more is asked of
    /// Accessibility for it (at most an answer already on its way).
    @Test(arguments: ["esc", "space", "change"]) func nothingIsAskedOnceTheDraftEnds(_ how: String) throws {
        let report = try Self.run("stop:\(how)")
        #expect(report["composingInA"] == "true", "premise: \(report)")
        #expect(report["ended"] == "true", "the draft didn't end (\(how)): \(report)")
        let (atEnd, later) = (Int(report["readsAtEnd"] ?? "") ?? -1, Int(report["readsLater"] ?? "") ?? -1)
        #expect(atEnd >= 0 && later >= atEnd && later - atEnd <= 1,
                "Accessibility still asked after the draft ended: \(atEnd) reads at its end, \(later) a while later: \(report)")
    }

    /// A draft started in B after the one from A ended is B's own: it stays live while B has the focus (A's element is
    /// no longer the one compared), Space puts 我 into B, and nothing of A's draft is there; a draft started in B ends in
    /// turn when the focus moves back to A.
    @Test func aDraftStartedInTheNewFieldIsItsOwn() throws {
        let report = try Self.run("new-draft")
        #expect(report["endedInB"] == "true", "the draft from A is still live in B: \(report)")
        #expect(report["composingInB"] == "true" && report["panelInB"] == "true", "B's own draft ended in B: \(report)")
        #expect(report["typed"] == "我", "B holds \"\(report["typed"] ?? "?")\": \(report)")
        #expect(report["composingBackInA"] == "false" && report["panelBackInA"] == "false" && report["typedBackInA"] == "我",
                "B's draft followed the focus back to A: \(report)")
    }

    /// After KeptDraftControllerTests' harness, before ControllerOffMainTests' (whose dispatch, after this one's, is
    /// never reached): the ways.
    static let harness = #"""

    /// A stand-in for librime (the core's tests' FakeEngine, smaller): whole-input candidates from a tiny dictionary;
    /// Space puts the first in, ⏎ the letters, Esc drops them.
    final class FieldChangeEngine: PinyinEngine {
        let dictionary = ["nihao": ["你好", "拟好"], "wo": ["我", "窝"]]
        var input = ""
        var ascii = false
        private var pending: String?

        var words: [String] { input.isEmpty ? [] : dictionary[input] ?? [input] }

        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            if ascii || mask & (RimeKey.releaseMask | RimeKey.controlMask | RimeKey.altMask | RimeKey.superMask) != 0 { return false }
            let composing = !input.isEmpty
            switch keycode {
            case 0x61...0x7A:
                input.append(Character(Unicode.Scalar(UInt8(keycode))))
                return true
            case RimeKey.space where composing: return put(words.first ?? input)
            case RimeKey.returnKey where composing: return put(input)
            case RimeKey.backSpace where composing:
                input.removeLast()
                return true
            case RimeKey.escape where composing:
                input = ""
                return true
            default:
                return composing
            }
        }

        private func put(_ text: String) -> Bool {
            pending = (pending ?? "") + text
            input = ""
            return true
        }

        func takeCommit() -> String? {
            defer { pending = nil }
            return pending
        }

        func snapshot() -> EngineSnapshot {
            EngineSnapshot(isComposing: !input.isEmpty, preedit: input, cursor: input.count,
                           candidates: words.enumerated().map { EngineCandidate(label: String($0.offset + 1), text: $0.element) },
                           isAsciiMode: ascii)
        }

        func selectCandidate(onPage index: Int) -> Bool {
            guard words.indices.contains(index) else { return false }
            return put(words[index])
        }

        func commitComposition() -> String? {
            guard !input.isEmpty else { return nil }
            _ = put(words.first ?? input)
            return takeCommit()
        }

        var rawInput: String { input }
        func clearComposition() { input = "" }
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    @MainActor
    enum FieldChange {
        /// Each time the focused element is asked of the child's Accessibility, from any thread.
        static let reads = OffMainCount()
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var panel: Bool { CandidatePanel.shared.isShowing }
        static var composing: Bool { controller.composer.isComposing }
        static let codes: [Character: UInt16] = ["n": 45, "i": 34, "h": 4, "a": 0, "o": 31, "w": 13, "q": 12]

        /// The child's controller (KeptDrafts': the Mac's answers the child's own, element "A" told), the element asked
        /// counted; for pinyin, Chinese first, typed with the stand-in engine.
        static func make(pinyin: Bool) {
            KeptDrafts.make()
            let element = KeptDrafts.element
            DraftKeeper.shared.readers.identity = {
                reads.add("identity")
                return element.identity
            }
            guard pinyin else { return }
            var config = Config.default
            config.setOrder([Language.chinese, .english])
            config.typeOutMistakes = false
            config.autocomplete = false
            config.findRaycastScripts = false
            let settings = config
            let engine = FieldChangeEngine()
            controller.services.loadSettings = { settings }
            controller.services.levelOne = { .engine(engine) }
            controller.services.engineIsValid = { _ in true }
            controller.services.usableLanguages = { $0 }  // the Chinese pack as if installed: the stand-in is its engine
            controller.services.englishDictionary = { nil }
            controller.applySettings()
            controller.ensureEngine()
        }

        /// A key down as the app hands it over; one the input method doesn't take, the app types (text: never an arrow's
        /// or Esc's).
        static func press(_ characters: String, code: UInt16, shift: Bool = false, into field: OffMainField) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                         characters: characters, charactersIgnoringModifiers: shift ? "2" : characters,
                                         isARepeat: false, keyCode: code)!
            let handled = controller.handle(event, client: field)
            let text = characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
            if !handled, text { field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }

        static func type(_ letters: String, into field: OffMainField) {
            for letter in letters { press(String(letter), code: codes[letter] ?? 0, into: field) }
        }

        static func space(_ field: OffMainField) { press(" ", code: 49, into: field) }

        /// The page's field (one client for A and B) of `app`, activated, Accessibility telling `told` has the focus; in
        /// it `nihao` (pinyin) or "@q" (the @ list, its text "q"), and a while for the element to be told.
        static func draft(_ kind: String, app: String, told: String? = "A", trusted: Bool? = nil) -> OffMainField {
            make(pinyin: kind == "pinyin")
            if let trusted { DraftKeeper.shared.readers.trusted = { trusted } }
            KeptDrafts.element.set(told)
            let field = OffMainField()
            field.app = app
            controller.activateServer(field)
            if kind == "pinyin" {
                type("nihao", into: field)
            } else {
                press("@", code: 19, shift: true, into: field)
                press("q", code: 12, into: field)
            }
            OffMain.pump(0.3)
            OffMain.say("composingInA", composing)
            OffMain.say("panelInA", panel)
            return field
        }

        /// A person's next key after the focus moved (or not): up to a second, sooner once the draft ended (a busy
        /// machine's poll may come late; one that ends it never ends it early).
        static func personsPause() {
            let start = Date()
            OffMain.pump(1) { !composing && !panel }
            OffMain.say("waitedMs", Int(Date().timeIntervalSince(start) * 1000))
        }

        /// What the draft is a moment after the focus moved (or not), then the key that would put it in: Space on the
        /// pinyin, → on the @ list (its typed text, as typed).
        static func afterAWhile(_ kind: String, in field: OffMainField) {
            personsPause()
            OffMain.say("composing", composing)
            OffMain.say("panel", panel)
            OffMain.say("kept", controller.session.keepsDraft)
            OffMain.say("typedBeforeKey", field.document)
            if kind == "pinyin" { space(field) } else { press("\u{F703}", code: 124, into: field) }
            OffMain.pump(0.2)
            OffMain.say("typed", field.document)
            OffMain.say("composingAfterKey", composing)
            OffMain.say("panelAfterKey", panel)
        }

        /// The focus to B (`to`), told by nothing but Accessibility: no click, no activation, no deactivation.
        static func change(_ kind: String, app: String, to: String) {
            let field = draft(kind, app: app)
            KeptDrafts.element.set(to)
            afterAWhile(kind, in: field)
        }

        /// No element told: WeChat's all along (Accessibility allowed); "A" then none; none then "B".
        static func none(_ way: String) {
            let (app, first, now): (String, String?, String?) = switch way {
            case "wechat": ("com.tencent.xinWeChat", nil, nil)
            case "to-none": ("com.google.Chrome", "A", nil)
            default: ("com.google.Chrome", nil, "B")
            }
            let field = draft("pinyin", app: app, told: first, trusted: way == "wechat" ? true : nil)
            KeptDrafts.element.set(now)
            afterAWhile("pinyin", in: field)
        }

        /// Back in `field` with `told` the element: what shows, then Space.
        static func back(to field: OffMainField, told: String?) {
            KeptDrafts.element.set(told)
            controller.activateServer(field)
            OffMain.pump(0.3)
            OffMain.say("restored", !controller.session.keepsDraft && composing && panel)
            OffMain.say("typedBack", field.document)
            space(field)
            OffMain.pump(0.2)
            OffMain.say("typed", field.document)
        }

        /// WeChat: the draft live a while (its element none), ⌘Tab away (the field left: kept), a while, back.
        static func weChatAway() {
            let field = draft("pinyin", app: "com.tencent.xinWeChat", told: nil, trusted: true)
            OffMain.pump(0.5)
            controller.deactivateServer(field)
            OffMain.say("keptOnLeave", controller.session.keepsDraft)
            OffMain.pump(0.5)
            OffMain.say("keptWhileAway", controller.session.keepsDraft)
            back(to: field, told: nil)
        }

        /// A page's draft live a while, its field left (kept), another element told a while with no controller
        /// activated, then back in its field ("A").
        static func kept() {
            let field = draft("pinyin", app: "com.google.Chrome")
            OffMain.pump(0.5)
            controller.deactivateServer(field)
            OffMain.say("keptOnLeave", controller.session.keepsDraft)
            KeptDrafts.element.set("B")
            OffMain.pump(0.5)
            OffMain.say("keptWhileAway", controller.session.keepsDraft)
            back(to: field, told: "A")
        }

        static func click() {
            let field = draft("pinyin", app: "com.google.Chrome")
            controller.pointerDown()
            OffMain.pump(0.3)
            OffMain.say("composing", composing)
            OffMain.say("panel", panel)
            OffMain.say("typed", field.document)
        }

        /// The self-test's field (`clientOverride`): the pinyin typed, another element told a while, then Space.
        static func selfTest() {
            make(pinyin: true)
            let field = OffMainField()
            controller.clientOverride = field
            controller.activateServer(field)
            type("nihao", into: field)
            OffMain.pump(0.3)
            OffMain.say("composingInA", composing)
            KeptDrafts.element.set("B")
            OffMain.pump(0.5)
            OffMain.say("composing", composing)
            OffMain.say("reads", reads.get("identity"))
            space(field)
            OffMain.pump(0.2)
            OffMain.say("typed", field.document)
        }

        /// The draft live a while, then ended (`how`): what is asked of Accessibility then, and a while later.
        static func stop(_ how: String) {
            let field = draft("pinyin", app: "com.google.Chrome")
            OffMain.pump(0.5)
            switch how {
            case "esc": press("\u{1B}", code: 53, into: field)
            case "space": space(field)
            default:
                KeptDrafts.element.set("B")
                OffMain.pump(3) { !composing }
            }
            OffMain.say("ended", !composing && !panel)
            OffMain.say("readsAtEnd", reads.get("identity"))
            OffMain.pump(0.6)
            OffMain.say("readsLater", reads.get("identity"))
        }

        /// The draft from A ended in B; `wo` typed in B, a while, Space; `wo` again, then the focus back to A.
        static func newDraft() {
            let field = draft("pinyin", app: "com.google.Chrome")
            KeptDrafts.element.set("B")
            personsPause()
            OffMain.say("endedInB", !composing && !panel)
            type("wo", into: field)
            OffMain.pump(1)
            OffMain.say("composingInB", composing)
            OffMain.say("panelInB", panel)
            space(field)
            OffMain.pump(0.2)
            OffMain.say("typed", field.document)
            type("wo", into: field)
            OffMain.pump(0.3)
            KeptDrafts.element.set("A")
            personsPause()
            OffMain.say("composingBackInA", composing)
            OffMain.say("panelBackInA", panel)
            OffMain.say("typedBackInA", field.document)
        }

        static func run(_ way: String) -> Bool {
            let parts = way.components(separatedBy: ":")
            switch parts.first {
            case "change" where parts.count == 3: change(parts[1], app: parts[2], to: "B")
            case "same" where parts.count == 3: change(parts[1], app: parts[2], to: "A")
            case "none" where parts.count == 2: none(parts[1])
            case "stop" where parts.count == 2: stop(parts[1])
            case "wechat-away": weChatAway()
            case "kept": kept()
            case "click": click()
            case "selftest": selfTest()
            case "new-draft": newDraft()
            default: return false
            }
            return true
        }
    }

    MainActor.assumeIsolated {
        guard FieldChange.run(arguments.first ?? "") else {
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#
}

/// The child this suite's ways run in: compiled once, run once for each.
enum FieldChangeEndsDraftChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way`: its "REPORT key=value" lines.
    static func run(_ way: String) throws -> [String: String] {
        let result = try launch([way])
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

    static func launch(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let executable = try compiled.get()
        let home = TestScratch.temporary("fieldchange-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        let log = TestScratch.temporary("fieldchange-\(UUID().uuidString).log")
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
            throw Failure(description: "the child (\(arguments.first ?? "")) didn't finish in 90 s:\n\((try? String(contentsOf: log, encoding: .utf8)) ?? "")")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return (process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus, output)
    }

    /// main.swift up to its dispatch, then KeptDraftControllerTests' harness, this suite's (with its dispatch) and
    /// ControllerOffMainTests' (the fields and the controller's set-up they share).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("fieldchange-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let harnesses = KeptDraftControllerTests.harness + FieldChangeEndsDraftAcceptanceTests.harness + ControllerOffMainChild.harness
        try (String(main[..<cut.upperBound]) + harnesses).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("fieldchange")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }
}
