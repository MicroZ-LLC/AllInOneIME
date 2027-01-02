import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ControllerOffMainTests {
    @Test func leavingTheFieldWhileTheStopSettlesStillTakesTheTypoOut() throws {
        let report = try ControllerOffMainChild.run("blur")
        let typed = report["typed"] ?? ""
        #expect(report["caught"] == "true", "the test missed its moment (no typo the field didn't tell yet): \(report)")
        #expect(ControllerOffMainChild.intended.hasPrefix(typed) && typed.count >= 2,
                "the field holds \"\(typed)\": a typo left in it, or more than was typed before leaving")
        #expect(typed != ControllerOffMainChild.intended, "the rest was typed after the field was left")
        #expect(report["typingOut"] == "false", "still typing out: \(report)")
    }

    @Test func keysTypedWhileTheStopSettlesAreTypedOnceItDoes() throws {
        let control = try ControllerOffMainChild.run("control")
        let report = try ControllerOffMainChild.run("keys")
        #expect(report["caught"] == "true", "the test missed its moment (no typo the field didn't tell yet): \(report)")
        let after = control["typed"] ?? ""
        #expect(report["typed"] == ControllerOffMainChild.intended + after,
                "the field holds \"\(report["typed"] ?? "")\", not the whole text and then \"\(after)\"")
        #expect(report["input"] == control["input"], "what is being typed is \"\(report["input"] ?? "")\", not \"\(control["input"] ?? "")\"")
        #expect(report["typingOut"] == "false" && report["fixKept"] == "true", "\(report)")
    }

    @Test func returnWhileTheStopSettlesSettlesItAndNoKeyIsLost() throws {
        let control = try ControllerOffMainChild.run("control-return")
        let report = try ControllerOffMainChild.run("keys-return")
        #expect(report["caught"] == "true", "the test missed its moment (no typo the field didn't tell yet): \(report)")
        let after = control["typed"] ?? ""
        let typed = report["typed"] ?? ""
        #expect(!after.isEmpty && typed.hasSuffix(after), "the field holds \"\(typed)\", not ending in \"\(after)\"")
        let text = String(typed.dropLast(after.count))
        #expect(ControllerOffMainChild.oneEditApart(text, ControllerOffMainChild.intended), "the text typed out is \"\(text)\"")
        #expect(report["typingOut"] == "false" && report["fixKept"] == "true", "\(report)")
    }

    @Test func thePauseReadAsksAccessibilityOffTheMainThread() throws {
        let report = try ControllerOffMainChild.run("pause")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread \(report["onMain"] ?? "?") times: \(report)")
        #expect(Int(report["offMain"] ?? "") ?? 0 >= 1, "never asked: \(report)")
        #expect(report["read"] == "true", "the field's read after the pause never came: \(report)")
        #expect(Int(report["ofTheFieldsApp"] ?? "") ?? 0 >= 1 && report["ofAnother"] == "0", "\(report)")
    }

    @Test func thePasswordFieldIsAskedOfTheAppBeingTypedIn() throws {
        let report = try ControllerOffMainChild.run("password-field")
        #expect(report["onMain"] == "0" && report["ofTheFieldsApp"] == "1" && report["ofAnother"] == "0", "\(report)")
        #expect(report["noApp"] == "unknown" && report["notRunning"] == "unknown", "\(report)")
        #expect(report["askedInSecureInput"] == "0", "Accessibility asked while secure input is on: \(report)")
    }

    @Test func clearHistoryJustBeforeSIGTERMIsDone() throws {
        let folder = TestScratch.temporary("offmain-terminate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("clipboard-history.json")
        let start = Date()
        let result = try ControllerOffMainChild.launch(["terminate", file.path])
        let took = Date().timeIntervalSince(start)
        #expect(result.output.contains("TERMINATING"), "the child never sent the signal:\n\(result.output)")
        #expect(result.status == 0, "exit \(result.status):\n\(result.output)")
        let kept = FileManager.default.fileExists(atPath: file.path)
        #expect(!kept, "the history cleared before SIGTERM is back (\(took) s):\n\(result.output)")
        #expect(took < 10, "\(took) s")
    }

    @Test func theGapBeforeASuggestionFollowsItsLight() throws {
        let report = try ControllerOffMainChild.run("ghost-light")
        #expect(report["lit"] == "gap", "\(report)")
        #expect(report["putOut"] == "no gap", "Increase Contrast came on beside a suggestion: \(report)")
        #expect(report["litAgain"] == "gap", "Increase Contrast went off beside a suggestion: \(report)")
        #expect(report["offerKept"] == "true", "\(report)")
        #expect(report["dark"] == "true" && report["lightAgain"] == "true", "the tint after the appearance changed: \(report)")
        #expect(report["beforeNoRoom"] == "no gap" && report["noRoom"] == "hidden", "no room for the gap: \(report)")
    }

    @Test func aStaleFieldFrameIsNotTakenForTheNewerSuggestion() throws {
        let report = try ControllerOffMainChild.run("ghost")
        #expect(report["shown"] == "true", "the gray text never showed (no screen?): \(report)")
        #expect(report["frame"] == "second", "the field frame kept is \(report["frame"] ?? "?"), not the second's: \(report)")
        #expect(report["firstAskedAgain"] == "false", "the first field was asked for the second's place: \(report)")
    }

    @Test(arguments: ["password", "another", "late", "secure", "alike"])
    func aClickInAnotherFieldOfThePageLeavesItWithoutTheRest(_ way: String) throws {
        let report = try ControllerOffMainChild.run("click-" + way)
        #expect(report["caught"] == "true", "nothing was typed yet, or all of it: \(report)")
        #expect(report["typed"] == (way == "alike" ? ControllerOffMainChild.alike : ""), "the rest went into the field clicked: \(report)")
        #expect(report["typingOut"] == "false", "still typing out: \(report)")
    }

    @Test(arguments: ["password", "late", "finished"])
    func wordsHeardDoNotGoIntoThePasswordFieldClicked(_ way: String) throws {
        let report = try ControllerOffMainChild.run("heard-" + way)
        #expect(report["finishing"] == "true", "the dictation wasn't waiting for its text: \(report)")
        #expect(report["typed"] == "", "the words heard went into the password field: \(report)")
    }

    @Test func wordsHeardStillGoInAfterAClick() throws {
        let report = try ControllerOffMainChild.run("heard-same")
        #expect(report["finishing"] == "true" && report["typed"] == "hello there", "\(report)")
    }

    @Test(arguments: ["same", "twice", "blur", "background", "terminal", "start", "middle"])
    func aClickInTheSameFieldTypesTheRestWhereItWas(_ way: String) throws {
        let report = try ControllerOffMainChild.run("click-" + way)
        #expect(report["caught"] == "true", "nothing was typed yet, or all of it: \(report)")
        #expect(report["typed"] == ControllerOffMainChild.intended, "\(report)")
    }

    @Test func theSuggestionEndsWithTheSettingsSearchField() throws {
        let report = try ControllerOffMainChild.run("settings-ghost")
        #expect(report["shown"] == "true", "the gray text never showed (no screen?): \(report)")
        #expect(report["focused"] == "true", "the search field never took the focus: \(report)")
        #expect(report["inside"] == "true", "the gray text runs past the field: \(report)")
    }

    @Test func theWindowFrameToldDuringTheFirstPlacementIsLearned() throws {
        let report = try ControllerOffMainChild.run("window")
        #expect(report["asked"] == "1", "\(report)")
        #expect(report["during"] == "true", "the answer didn't come while the field was asked (the test missed its moment): \(report)")
        #expect(report["window"] == "learned", "the window's frame was dropped: \(report)")
    }

    @Test func withoutAccessibilityThePanelIsPlacedOnce() throws {
        let report = try ControllerOffMainChild.run("untrusted")
        #expect(report["shown"] == "true", "\(report)")
        #expect(report["caretReads"] == "0", "Accessibility's caret was read without Accessibility allowed: \(report)")
        #expect(report["placements"] == "1", "the panel was placed again for nothing: \(report)")
    }
}

enum ControllerOffMainChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let intended = "Thanks for the quick reply, I will look into it tomorrow morning and get back to you."

    static let alike = String(intended.prefix(30)) + String(repeating: "x", count: 50)

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func oneEditApart(_ a: String, _ b: String) -> Bool {
        let (x, y) = (Array(a), Array(b))
        if x == y { return true }
        let prefix = zip(x, y).prefix { $0 == $1 }.count
        let suffix = zip(x.reversed(), y.reversed()).prefix { $0 == $1 }.count
        return max(x.count, y.count) - min(prefix + suffix, min(x.count, y.count)) <= 1
    }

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
        let home = TestScratch.temporary("offmain-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        let log = TestScratch.temporary("offmain-\(UUID().uuidString).log")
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

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("offmain-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let tap = """
        if let way = arguments.first, way.hasPrefix("tap-") {
            MainActor.assumeIsolated { TapCheck.run(way) }
            exit(0)
        }
        if let way = arguments.first, way.hasPrefix("round-") {
            MainActor.assumeIsolated { UpdateRound.run(way) }
            exit(0)
        }
        if let way = arguments.first, way.hasPrefix("beta-") {
            MainActor.assumeIsolated { BetaChannelRound.run(way) }
            exit(0)
        }
        if let way = arguments.first, way.hasPrefix("replace-") {
            MainActor.assumeIsolated { ReplaceRound.run(way) }
            exit(0)
        }
        if let way = arguments.first, way.hasPrefix("place-") {
            MainActor.assumeIsolated { PlacingRound.run(way) }
            exit(0)
        }
        if let way = arguments.first, way.hasPrefix("agent-") {
            MainActor.assumeIsolated { AgentReturnRound.run(way) }
            exit(0)
        }

        """
        try (String(main[..<cut.upperBound]) + tap + KeptDraftControllerTests.harness + harness)
            .write(to: mainFile, atomically: true, encoding: .utf8)
        let fake = scratch.appendingPathComponent("FakeAccessibility.swift")
        try MagicChordOutsideFieldAcceptanceTests.fakeAccessibility.write(to: fake, atomically: true, encoding: .utf8)
        let round = scratch.appendingPathComponent("UpdateRound.swift")
        try UpdateRoundHarness.swift.write(to: round, atomically: true, encoding: .utf8)
        let agents = scratch.appendingPathComponent("AgentReturnRound.swift")
        try (AgentReturnHarness.swift + AgentMonitorHarness.swift + AgentResultHarness.swift).write(to: agents, atomically: true, encoding: .utf8)
        let replacing = scratch.appendingPathComponent("SelectionReplaced.swift")
        let placesResultCaret = fm.fileExists(atPath: sources.appendingPathComponent("ResultCaret.swift").path)
        let placesLinesCaret = fm.fileExists(atPath: sources.appendingPathComponent("LinesCaret.swift").path)
        try (SelectionReplacedHarness.swift + (placesResultCaret ? "" : SelectionReplacedHarness.withoutResultCaret)
            + (placesLinesCaret ? "" : SelectionReplacedHarness.withoutLinesCaret)).write(to: replacing, atomically: true, encoding: .utf8)
        let placing = scratch.appendingPathComponent("PlacingRound.swift")
        try PlacingTextHarness.swift.write(to: placing, atomically: true, encoding: .utf8)
        let beta = scratch.appendingPathComponent("BetaChannelRound.swift")
        try (BetaChannelHarness.swift + BetaNoticeHarness.swift).write(to: beta, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }
            .map { file in
                switch file.lastPathComponent {
                case "KeyGuard.swift": try AuditEKeyTapCallbackTests.copyGuard(file, to: scratch)
                case "MagicChordSharing.swift": try SharedCombinationHarness.copySharing(file, to: scratch)
                default: file.path
                }
            }.sorted()
        let executable = scratch.appendingPathComponent("offmain")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path, fake.path, round.path, agents.path, replacing.path, placing.path, beta.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    static let harness = SystemPasswordDialogTests.harness + offMain

    private static let offMain = #"""
    import SwiftUI

    final class OffMainField: NSObject, IMKTextInput {
        var document = ""
        private(set) var told = ""
        var lag: TimeInterval = 0
        var spins: TimeInterval = 0
        var spun: () -> Bool = { false }
        var rect = NSRect(x: 420, y: 560, width: 1, height: 18)
        var app = "com.example.offmain"
        var asked = 0
        var caret: NSRange?
        var reach = Int.max

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let whole = document as NSString
            if replacementRange.location != NSNotFound, NSMaxRange(replacementRange) <= whole.length {
                document = whole.replacingCharacters(in: replacementRange, with: text)
            } else {
                document += text
            }
            let now = document
            if lag == 0 { told = now } else { DispatchQueue.main.asyncAfter(deadline: .now() + lag) { self.told = now } }
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
        func selectedRange() -> NSRange {
            asked += 1
            return caret ?? NSRange(location: (told as NSString).length, length: 0)
        }
        func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            let whole = told as NSString
            let at = caret?.location ?? whole.length
            guard range.location != NSNotFound, NSMaxRange(range) <= whole.length,
                  reach == .max || range.location >= at - reach && NSMaxRange(range) <= at + reach else { return nil }
            return NSAttributedString(string: whole.substring(with: range))
        }
        func length() -> Int { (told as NSString).length }
        func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                            inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
        func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
            asked += 1
            if spins > 0 {
                let until = Date().addingTimeInterval(spins)
                spins = 0
                while !spun(), Date() < until { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002)) }
            }
            lineRect?.pointee = rect
            return [:]
        }
        func validAttributesForMarkedText() -> [Any]! { [] }
        func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
        func selectMode(_ modeIdentifier: String!) {}
        func supportsUnicode() -> Bool { true }
        func bundleIdentifier() -> String! { app }
        func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
        func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
        func uniqueClientIdentifierString() -> String! { "offmain-\(app)" }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
            asked += 1
            return rect
        }
    }

    final class OffMainCount: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int] = [:]
        func add(_ key: String) { lock.withLock { counts[key, default: 0] += 1 } }
        func get(_ key: String) -> Int { lock.withLock { counts[key] ?? 0 } }
    }

    @MainActor
    enum OffMain {
        static let intended = "Thanks for the quick reply, I will look into it tomorrow morning and get back to you."
        static let alike = String(intended.prefix(30)) + String(repeating: "x", count: 50)
        static var controller: AllInOneIMEInputController!

        static func say(_ key: String, _ value: Any) {
            print("REPORT \(key)=\(value)")
            fflush(stdout)
        }

        @discardableResult
        static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                if done() { return true }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002))
            }
            return done()
        }

        static func make() {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            var config = Config.default
            config.setOrder([Language.english])
            config.typeOutMistakes = true
            config.autocomplete = false
            config.findRaycastScripts = false
            LiveExtensions.shownFound = []
            controller.services.loadSettings = { config }
            controller.services.secureInputActive = { false }
            controller.applySettings()
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
            KeyGuard.shared.disabled = true
            _ = NSApplication.shared
        }

        static func press(_ characters: String, code: UInt16, into field: OffMainField) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                         isARepeat: false, keyCode: code)!
            if !controller.handle(event, client: field) { field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }

        static func typeOutToATypo(_ field: OffMainField) -> Bool {
            controller.typeOutRandom = { 0.001 }
            controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 100_000_000) }
            field.lag = 0.06
            controller.apply([.typeOut(intended)], client: field)
            return pump(10) { !intended.hasPrefix(field.document) && field.told != field.document }
        }

        static func blur() {
            make()
            let field = OffMainField()
            let caught = typeOutToATypo(field)
            controller.deactivateServer(field)
            pump(3) { !controller.isTypingOut }
            pump(0.3)
            say("caught", caught)
            say("typed", field.document)
            say("typingOut", controller.isTypingOut)
        }

        static func clicked(_ way: String) {
            make()
            nonisolated(unsafe) var secure = false
            SecureInput.probe = { secure ? { -1 } : nil }
            let page = OffMainField()
            if way == "terminal" { (page.app, page.lag) = ("com.apple.Terminal", 1000) }
            controller.typeOutRandom = { 0.99 }
            controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 10_000_000) }
            controller.apply([.typeOut(intended)], client: page)
            let far = ["start", "middle", "alike"].contains(way)
            let typed = pump(10) { page.document.utf16.count >= (far ? 55 : 20) }
            let caught = typed && page.document != intended && intended.hasPrefix(page.document)
            func moveOn() {
                page.insertText("", replacementRange: NSRange(location: 0, length: page.length()))
                secure = way == "password" || way == "secure"
            }
            controller.typeOutSleep = { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
            switch way {
            case "same":
                page.caret = NSRange(location: 3, length: 0)
                controller.pointerDown()
            case "start", "middle":
                page.reach = 25
                page.caret = NSRange(location: way == "start" ? 0 : 27, length: 0)
                controller.pointerDown()
            case "alike":
                page.insertText(alike, replacementRange: NSRange(location: 0, length: page.length()))
                page.caret = NSRange(location: 0, length: 0)
                controller.pointerDown()
            case "twice":
                page.caret = NSRange(location: 3, length: 0)
                controller.pointerDown()
                pump(0.1)
                controller.pointerDown()
            case "blur":
                controller.pointerDown()
                controller.leaveField(.blur, client: page, insertingRest: false)
            case "terminal":
                controller.pointerDown()
            case "background":
                (SecureInput.bundleID, SecureInput.frontmost) = ({ _ in "com.example.background" }, { 1 })
                SecureInput.probe = { { 4242 } }
                controller.pointerDown()
            case "late":
                controller.pointerDown()
                pump(0.1)
                moveOn()
            case "secure":
                moveOn()
            default:
                moveOn()
                controller.pointerDown()
            }
            pump(1)
            say("caught", caught)
            say("typed", page.document)
            say("typingOut", controller.isTypingOut)
        }

        static func heard(_ way: String) {
            make()
            nonisolated(unsafe) var secure = false
            SecureInput.probe = { secure ? { -1 } : nil }
            let page = OffMainField()
            controller.activateServer(page)
            controller.clientOverride = page
            _ = controller.session.ensureEngine()
            let composer = controller.composer, control: Modifiers = [.control, .leftControl]
            composer.voiceEnabled = true
            func tapPair(at time: TimeInterval) {
                _ = composer.handleFlagsChanged(key: .function, modifiers: .function, timestamp: time)
                _ = composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: control.union(.function), timestamp: time + 0.05)
                _ = composer.handleFlagsChanged(key: .function, modifiers: control, timestamp: time + 0.1)
                _ = composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: [], timestamp: time + 0.15)
            }
            tapPair(at: 1000)
            guard case let .listening(id, _) = composer.voice else { return say("finishing", false) }
            _ = composer.voiceText("hello there", id: id)
            tapPair(at: 1010)
            say("finishing", composer.voice == .finishing(id: id, text: "hello there"))
            secure = way == "password" || way == "finished"
            if way == "finished" { controller.received(.voice(.finished("hello there", id: id))) } else { controller.pointerDown() }
            pump(0.1)
            if way == "late" { secure = true }
            pump(0.8)
            say("typed", page.document)
        }

        static let keys: [(String, UInt16)] = [("a", 0), ("b", 11), ("c", 8)]
        static let keysThenReturn: [(String, UInt16)] = [("a", 0), ("\r", 36)]

        static func control(_ keys: [(String, UInt16)]) {
            make()
            let field = OffMainField()
            for (key, code) in keys {
                press(key, code: code, into: field)
                pump(0.015)
            }
            pump(0.5)
            say("typed", field.document)
            say("input", controller.preedit)
        }

        static func keysWhileSettling(_ keys: [(String, UInt16)]) {
            make()
            let field = OffMainField()
            let caught = typeOutToATypo(field)
            for (key, code) in keys {
                press(key, code: code, into: field)
                pump(0.015)
            }
            pump(3) { !controller.isTypingOut }
            pump(0.5)
            say("caught", caught)
            say("typed", field.document)
            say("input", controller.preedit)
            say("typingOut", controller.isTypingOut)
            say("fixKept", !LearnedShared.store.typosOff(in: field.app))
        }

        static func pause() {
            make()
            let count = OffMainCount()
            let field = OffMainField()
            let app = field.app
            AllInOneIMEInputController.focusedFieldReaders.isSecure = { asked in
                count.add(Thread.isMainThread ? "main" : "off")
                count.add(asked == app ? "app" : "another")
                return false
            }
            field.insertText("hello there", replacementRange: NSRange(location: NSNotFound, length: 0))
            controller.passwordField = nil
            let before = field.asked
            controller.readFieldAfterPause(id: 1, in: field)
            pump(2) { field.asked > before }
            let read = field.asked > before
            pump(0.2)
            say("onMain", count.get("main"))
            say("offMain", count.get("off"))
            say("ofTheFieldsApp", count.get("app"))
            say("ofAnother", count.get("another"))
            say("read", read)
        }

        static func passwordField() {
            make()
            let count = OffMainCount()
            let field = OffMainField()
            let app = field.app
            AllInOneIMEInputController.focusedFieldReaders.isSecure = { asked in
                count.add(Thread.isMainThread ? "main" : "off")
                count.add(asked == app ? "app" : "another")
                return false
            }
            controller.passwordField = nil
            controller.readPasswordField(focus: 1, in: field)
            pump(2) { count.get("off") + count.get("main") > 0 }
            pump(0.2)
            say("onMain", count.get("main"))
            say("ofTheFieldsApp", count.get("app"))
            say("ofAnother", count.get("another"))
            say("noApp", FocusedField.isSecure(in: nil).map { "\($0)" } ?? "unknown")
            say("notRunning", FocusedField.isSecure(in: "com.example.not-running").map { "\($0)" } ?? "unknown")
            let asked = count.get("off") + count.get("main")
            let services = controller.services
            controller.services.secureInputActive = { true }
            controller.readPasswordField(focus: 2, in: field)
            pump(0.3)
            controller.services = services
            say("askedInSecureInput", count.get("off") + count.get("main") - asked)
        }

        static func ghost() {
            make()
            let gates = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]
            let count = OffMainCount()
            let screen = NSScreen.screens.first?.frame ?? .zero
            let frames = [NSRect(x: screen.midX - 300, y: screen.midY - 100, width: 600, height: 200),
                          NSRect(x: screen.midX - 250, y: screen.midY - 150, width: 500, height: 300)]
            AllInOneIMEInputController.focusedFieldReaders.frame = { _ in
                let asked = count.get("frame")
                count.add("frame")
                gates[min(asked, 1)].wait()
                return frames[min(asked, 1)]
            }
            let (first, second) = (OffMainField(), OffMainField())
            (first.app, second.app) = ("com.example.first", "com.example.second")
            first.rect = NSRect(x: screen.midX - 200, y: screen.midY, width: 1, height: 18)
            second.rect = NSRect(x: screen.midX - 150, y: screen.midY - 40, width: 1, height: 18)
            controller.placeGhost("first suggestion", in: first)
            let shown = GhostOverlay.shared.isVisible
            controller.hideGhost()
            controller.placeGhost("second suggestion", in: second)
            let firstAsked = first.asked
            gates[0].signal()
            pump(0.3)
            gates[1].signal()
            pump(0.3)
            say("shown", shown && GhostOverlay.shared.isVisible)
            let kept = controller.ghostField ?? nil
            say("frame", kept == frames[1] ? "second" : kept == frames[0] ? "first" : "\(String(describing: kept))")
            say("firstAskedAgain", first.asked != firstAsked)
            say("reads", count.get("frame"))
        }

        static func settingsGhost() {
            make()
            let screen = NSScreen.screens.first?.frame ?? .zero
            let window = NSPanel(contentRect: NSRect(x: screen.midX - 200, y: screen.midY - 30, width: 230, height: 60),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: TextField("", text: .constant("faster")).textFieldStyle(.plain).padding(.trailing, 40))
            window.orderFrontRegardless()
            pump(0.2)
            func textField(_ view: NSView?) -> NSTextField? { view as? NSTextField ?? view?.subviews.lazy.compactMap(textField).first }
            guard let search = textField(window.contentView), window.makeFirstResponder(search),
                  let getter = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)) else { return }
            let key: @convention(block) (AnyObject) -> NSWindow? = { _ in window }
            method_setImplementation(getter, imp_implementationWithBlock(key))
            let box = window.convertToScreen(search.convert(search.bounds, to: nil))
            let field = OffMainField()
            field.app = Updater.bundleID
            field.rect = NSRect(x: box.minX + 40, y: box.minY, width: 1, height: box.height)
            controller.placeGhost("a suggestion much longer than the search field of the settings is wide", in: field)
            pump(0.5)
            say("focused", (window.firstResponder as? NSTextView)?.isFieldEditor == true)
            say("shown", GhostOverlay.shared.isVisible)
            say("inside", GhostOverlay.shared.frame.maxX <= box.maxX)
            say("frames", "\(GhostOverlay.shared.frame) in \(box)")
            window.orderOut(nil)
        }

        static func ghostLight() {
            make()
            GhostOverlay.watchesPointer = false
            var allowed = true
            let overlay = GhostOverlay(lightIsAllowed: { allowed })
            let line = NSRect(x: -4000, y: -4000, width: 1, height: 18), place = GhostOverlay.Place(line: line, x: line.minX, font: nil)
            func state() -> String { overlay.text == nil ? "hidden" : overlay.ghost.lead > 0 ? "gap" : "no gap" }
            func turn(_ on: Bool) {
                allowed = on
                overlay.light.followDisplayOptions()
            }
            overlay.show("suggestion", at: place)
            let wide = overlay.frame.width, lead = overlay.ghost.lead
            say("lit", state())
            turn(false)
            say("putOut", overlay.frame.width == wide - lead ? state() : "width \(overlay.frame.width) of \(wide)")
            let room = overlay.ghost.chrome + overlay.ghost.minimumTextWidth
            turn(true)
            say("litAgain", overlay.frame.width == wide ? state() : "width \(overlay.frame.width) of \(wide)")
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
            say("dark", pump(2) { overlay.light.ground == .darkPage })
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
            say("lightAgain", pump(2) { overlay.light.ground == .lightPage })
            overlay.show(SessionOffer(kind: .reminder, text: "an offer"), at: place)
            turn(false)
            say("offerKept", overlay.ghost.offer != nil && overlay.isVisible)
            overlay.show("suggestion", at: place, field: NSRect(x: line.minX - 100, y: line.minY - 5, width: 100 + room + 3, height: 28))
            say("beforeNoRoom", state())
            turn(true)
            say("noRoom", state())
            overlay.hide()
        }

        static func window() {
            make()
            let count = OffMainCount()
            let frame = CGRect(x: 100, y: 100, width: 900, height: 700)
            var readers = AnchorReaders()
            readers.trusted = { true }
            readers.process = { _ in 4242 }
            readers.listedWindow = { _ in nil }
            readers.windowFrame = { _, _ in
                count.add("window")
                return (frame, false)
            }
            readers.caret = { _, _, _ in nil }
            AllInOneIMEInputController.anchorReaders = readers
            let field = OffMainField()
            field.rect = NSRect(x: 420, y: 560, width: 1, height: 18)
            var during = false
            field.spins = 10
            field.spun = {
                during = controller.anchorReads.window != nil
                return during
            }
            _ = controller.anchor(field)
            pump(0.3)
            say("asked", count.get("window"))
            say("during", during)
            say("window", controller.panelAnchor.window == frame ? "learned" : "\(String(describing: controller.panelAnchor.window))")
        }

        static func untrusted() {
            make()
            let count = OffMainCount()
            var readers = AnchorReaders()
            readers.trusted = { false }
            readers.process = { _ in 4242 }
            readers.listedWindow = { _ in CGRect(x: 0, y: 0, width: 1200, height: 800) }
            readers.windowFrame = { _, _ in nil }
            readers.caret = { _, _, _ in
                count.add("caret")
                return nil
            }
            AllInOneIMEInputController.anchorReaders = readers
            let field = OffMainField()
            field.rect = .zero
            CandidatePanel.shared.take(by: controller, .session({ _ in }))
            let before = controller.placements
            controller.show(.notice("a notice"), anchoredIn: field)
            let shown = CandidatePanel.shared.isShowing
            pump(0.4)
            say("shown", shown)
            say("caretReads", count.get("caret"))
            say("placements", controller.placements - before)
        }

        static func terminate(_ path: String) {
            let url = URL(fileURLWithPath: path)
            let first = ClipboardHistoryStore(url: url)
            first.record("a copy", at: Date(), limit: 20)
            first.waitForWrites()
            guard FileManager.default.fileExists(atPath: path) else {
                print("FAIL the history's file wasn't written")
                exit(3)
            }
            let held = Date().addingTimeInterval(0.35)
            let store = ClipboardHistoryStore(url: url, readFile: { url in
                while Date() < held { usleep(5_000) }
                return try? Data(contentsOf: url)
            })
            store.clear()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                print("TERMINATING")
                fflush(stdout)
                terminationSignal.resume()
                kill(getpid(), SIGTERM)
            }
            withExtendedLifetime(store) { RunLoop.main.run(until: Date().addingTimeInterval(5)) }
            print("FAIL still running 5 s after SIGTERM")
            exit(4)
        }
    }

    MainActor.assumeIsolated {
        switch arguments.first {
        case "blur": OffMain.blur()
        case "control": OffMain.control(OffMain.keys)
        case "keys": OffMain.keysWhileSettling(OffMain.keys)
        case "control-return": OffMain.control(OffMain.keysThenReturn)
        case "keys-return": OffMain.keysWhileSettling(OffMain.keysThenReturn)
        case "pause": OffMain.pause()
        case let way? where way.hasPrefix("heard-"): OffMain.heard(String(way.dropFirst("heard-".count)))
        case let way? where way.hasPrefix("click-"): OffMain.clicked(String(way.dropFirst("click-".count)))
        case "password-field": OffMain.passwordField()
        case "ghost": OffMain.ghost()
        case "settings-ghost": OffMain.settingsGhost()
        case "ghost-light": OffMain.ghostLight()
        case "window": OffMain.window()
        case "untrusted": OffMain.untrusted()
        case "terminate": OffMain.terminate(arguments.count > 1 ? arguments[1] : "")
        default:
            guard KeptDrafts.run(arguments.first ?? "") || Stable079KeptDrafts.run(arguments.first ?? "")
                || DraftClickAway.run(arguments.first ?? "") || SystemPasswordDialog.run(arguments.first ?? "") else {
                print("FAIL way \(arguments.first ?? "")")
                exit(3)
            }
        }
        fflush(stdout)
        exit(0)
    }
    """#
}
