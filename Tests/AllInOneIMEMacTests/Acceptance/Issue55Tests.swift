import AppKit
import Foundation
import Testing

@Suite(.serialized)
struct Issue55Tests {
    @Test func aTypeOutThatNeverEndsFailsTheScenario() throws {
        let failure = #expect(throws: Issue55Child.Failure.self) { try Issue55Child.run(.typeOut, .modifierHeld, holdingTypeOut: true) }
        let said = failure?.description ?? ""
        #expect(said.contains("still busy") && said.contains("still typing out"), "\(said)")
    }

    @Test(arguments: Issue55Child.Trigger.allCases, [Issue55Child.Window.modifierHeld, .slowCopy])
    func aTerminalPasteUnderWayIsNeverPostedIntoTheAppSwitchedTo(_ trigger: Issue55Child.Trigger, _ window: Issue55Child.Window) throws {
        let report = try Issue55Child.run(trigger, window)
        let when = "\(trigger.title), then \(window.title)"
        #expect(report.switchedBeforePasteKey, "the switch didn't come before the paste's ⌘V (the test missed its moment): \(report)")
        #expect(report.pasteKeysAfterSwitch == 0,
                "\(when): ⌘V was posted once \(Issue55Child.otherApp) was frontmost, which pasted \(report.otherAppGot.map(Issue55Child.Report.shown)): \(report)")
        #expect(!report.otherAppGot.contains(Issue55Child.copied),
                "\(when): \(Issue55Child.otherApp) pasted what the user had copied (\"\(Issue55Child.copied)\"): \(report)")
        #expect(report.clipboardAfter == Issue55Child.copied, "\(when): what the user copied is no longer on the clipboard: \(report)")
    }

    @Test func aTextNotPastedIsNeverPutOnOneLineIntoATerminalFieldLeftMeanwhile() throws {
        let report = try Issue55Child.run(.insert, .tooSlowCopy)
        let when = "\(Issue55Child.Trigger.insert.title), then \(Issue55Child.Window.tooSlowCopy.title)"
        #expect(report.switchedBeforePasteKey, "the switch didn't come before the paste's ⌘V (the test missed its moment): \(report)")
        #expect(report.pasteKeys == 0, "\(when): ⌘V was posted: \(report)")
        #expect(report.typedAfterLeft.isEmpty,
                "\(when): the text went into the terminal's field after it was left (\(Issue55Child.Report.shown(report.typedAfterLeft))): \(report)")
        #expect(report.clipboardAfter == Issue55Child.copied, "\(when): what the user copied is no longer on the clipboard: \(report)")
    }

    @Test(arguments: Issue55Child.Trigger.allCases)
    func aTerminalPasteWaitingForCommandIsPostedWhileTheTerminalStaysFrontmost(_ trigger: Issue55Child.Trigger) throws {
        let report = try Issue55Child.run(trigger, .stay)
        switch trigger {
        case .typeOut:
            #expect(report.typed == Issue55Child.answer.replacingOccurrences(of: "\n", with: ""), "the lines typed: \(report)")
            #expect(report.terminalGot == ["\n"], "the line break pasted: \(report)")
        case .insert:
            #expect(report.typed.isEmpty, "nothing typed: \(report)")
            #expect(report.terminalGot == [Issue55Child.answer], "the text pasted: \(report)")
        }
        #expect(report.otherAppGot.isEmpty, "no other app pasted: \(report)")
        #expect(report.clipboardAfter == Issue55Child.copied, "the clipboard put back: \(report)")
    }
}

enum Issue55Child {
    static let copied = "SECRET"
    static let answer = "echo one\necho two"
    static let otherApp = "Messages"

    enum Trigger: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case typeOut = "type-out"
        case insert
        var testDescription: String { rawValue }

        var title: String {
            switch self {
            case .typeOut: "a two-line result typed out into a terminal"
            case .insert: "⏎ on a two-line row in a terminal"
            }
        }
    }

    enum Window: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case modifierHeld = "modifier-held"
        case slowCopy = "slow-copy"
        case tooSlowCopy = "too-slow-copy"
        case stay
        var testDescription: String { rawValue }

        var title: String {
            switch self {
            case .modifierHeld: "⌘-Tab to \(Issue55Child.otherApp) while the paste waits for ⌘ to be let go"
            case .slowCopy: "⌘-Tab to \(Issue55Child.otherApp) while what was copied is kept (its app hands it over in 0.15 s)"
            case .tooSlowCopy: "⌘-Tab to \(Issue55Child.otherApp) while what was copied is kept (its app hands it over in 0.6 s)"
            case .stay: "⌘ let go in the terminal"
            }
        }

        var copyDelay: String {
            switch self {
            case .slowCopy: "0.15"
            case .tooSlowCopy: "0.6"
            case .modifierHeld, .stay: "0"
            }
        }
    }

    struct Report: Decodable, CustomStringConvertible {
        var switchedBeforePasteKey: Bool
        var pasteKeys: Int
        var pasteKeysAfterSwitch: Int
        var terminalGot: [String]
        var otherAppGot: [String]
        var typed: String
        var typedAfterLeft: String
        var clipboardAfter: String?
        var settled: Bool
        var busy: String?
        var output: String?

        var description: String {
            "switched before ⌘V \(switchedBeforePasteKey), \(pasteKeys) ⌘V (\(pasteKeysAfterSwitch) after the switch), terminal read "
                + "\(terminalGot.map(Self.shown)), \(Issue55Child.otherApp) read \(otherAppGot.map(Self.shown)), typed \(Self.shown(typed)) "
                + "(after the field was left: \(Self.shown(typedAfterLeft))), clipboard after: \(clipboardAfter.map(Self.shown) ?? "no text")"
                + (output.map { "\n\($0)" } ?? "")
        }

        static func shown(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\n", with: "\\n") + "\"" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static var thirdParty: URL {
        ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? repository.appendingPathComponent("ThirdParty")
    }

    static func run(_ trigger: Trigger, _ window: Window, holdingTypeOut: Bool = false) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let name = "com.allinoneime.inputmethod.issue55.\(UUID().uuidString)"
        defer { NSPasteboard(name: NSPasteboard.Name(name)).releaseGlobally() }
        let home = fm.temporaryDirectory.appendingPathComponent("issue55-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home.appendingPathComponent(".config/allinoneime"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let environment = ["CFFIXED_USER_HOME": home.path, "HOME": home.path]

        let log = fm.temporaryDirectory.appendingPathComponent("issue55-source-\(UUID().uuidString).log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        let source = Process()
        source.executableURL = executable
        source.arguments = ["source", window.copyDelay, name]
        source.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        source.standardOutput = handle
        source.standardError = handle
        try source.run()
        defer {
            if source.isRunning { source.terminate() }
            let stopped = Date().addingTimeInterval(2)
            while source.isRunning && Date() < stopped { Thread.sleep(forTimeInterval: 0.02) }
            if source.isRunning { kill(source.processIdentifier, SIGKILL) }
            source.waitUntilExit()
            try? handle.close()
            try? fm.removeItem(at: log)
        }
        let sourceLog = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        let ready = Date().addingTimeInterval(20)
        while !sourceLog().contains("READY") && source.isRunning && Date() < ready { Thread.sleep(forTimeInterval: 0.02) }
        guard sourceLog().contains("READY") else { throw Failure(description: "the copy's app never put it on the clipboard:\n\(sourceLog())") }

        let result = try command(executable, [trigger.rawValue, window.rawValue, name, log.path]
                                 + (holdingTypeOut ? ["hold-typing-out"] : []), environment: environment, timeout: 60)
        guard result.status == 0, let line = result.output.split(separator: "\n").last(where: { $0.hasPrefix("REPORT ") }) else {
            throw Failure(description: "the child (\(trigger.rawValue), \(window.rawValue)) failed (\(result.status)):\n\(result.output)")
        }
        var report = try JSONDecoder().decode(Report.self, from: Data(line.dropFirst("REPORT ".count).utf8))
        report.output = result.output.split(separator: "\n").filter { $0.hasPrefix("FAIL") }.joined(separator: "\n")
        if report.output?.isEmpty == true { report.output = nil }
        guard report.settled else {
            throw Failure(description: "the child (\(trigger.rawValue), \(window.rawValue)) was still busy when its time ran out (\(report.busy ?? "?")): \(report)")
        }
        return report
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("issue55-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Issue55Harness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubs = scratch.appendingPathComponent("Stubs.c"), stubsObject = scratch.appendingPathComponent("Stubs.o")
        try Issue55Harness.stubs.write(to: stubs, atomically: true, encoding: .utf8)
        let clang = try command(URL(fileURLWithPath: "/usr/bin/xcrun"), ["clang", "-c", stubs.path, "-o", stubsObject.path], timeout: 60)
        guard clang.status == 0 else { throw Failure(description: clang.output) }
        let executable = scratch.appendingPathComponent("issue55")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
            extraObjects: [stubsObject.path], executable: executable,
            timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("issue55-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "timed out: \(executable.lastPathComponent) \(arguments.first ?? "")\n"
                          + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}

private enum Issue55Harness {
    static let stubs = #"""
#include <stdint.h>
// Accessibility granted; the keys posted handed to the harness, never posted to the Mac; the modifier keys held as the
// harness says; no key tap made.
unsigned char AXIsProcessTrusted(void) { return 1; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return 1; }
static void (*posted)(void *event);
void issue55_on_post(void (*callback)(void *event)) { posted = callback; }
void CGEventPost(uint32_t tap, void *event) { if (posted) posted(event); }
static volatile uint64_t held;
static volatile int64_t reads;
void issue55_hold(uint64_t flags) { held = flags; }
int64_t issue55_flag_reads(void) { return reads; }
uint64_t CGEventSourceFlagsState(int32_t state) { reads += 1; return held; }
void *CGEventTapCreate(uint32_t tap, uint32_t place, uint32_t options, uint64_t mask, void *callback, void *info) { return 0; }
"""#

    static let swift = #"""

// MARK: - Issue #55's child (in place of main.swift's dispatch)

@_silgen_name("issue55_on_post") func issue55OnPost(_ callback: @convention(c) (UnsafeMutableRawPointer?) -> Void)
@_silgen_name("issue55_hold") func issue55Hold(_ flags: UInt64)
@_silgen_name("issue55_flag_reads") func issue55FlagReads() -> Int64

let issue55Copied = "SECRET"

// Ended by SIGTERM as any program is (main.swift ignores it, for the source `runServer` resumes): the test stops the
// copy's app so, and the child once it times out.
signal(SIGTERM, SIG_DFL)

if arguments.first == "source" {
    // The app the user copied in (a password manager): its text handed over when read, `delay` seconds after being asked.
    final class Issue55Source: NSObject, NSPasteboardItemDataProvider {
        let delay: TimeInterval
        init(delay: TimeInterval) { self.delay = delay }

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            print("ASKED \(type.rawValue)")
            fflush(stdout)
            Thread.sleep(forTimeInterval: delay)
            item.setString(issue55Copied, forType: type)
            print("PROVIDED \(type.rawValue)")
            fflush(stdout)
        }
    }
    guard arguments.count == 3 else { exit(2) }
    let source = Issue55Source(delay: Double(arguments[1]) ?? 0)
    let pasteboard = NSPasteboard(name: NSPasteboard.Name(arguments[2]))
    pasteboard.clearContents()
    let item = NSPasteboardItem()
    item.setDataProvider(source, forTypes: [.string])
    pasteboard.writeObjects([item])
    print("READY")
    fflush(stdout)
    // Never outlives the test for long, should it end without stopping this.
    DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(0) }
    withExtendedLifetime(source) { RunLoop.main.run() }
    exit(0)
}

// Never the user's keychain.
Platform.current.secrets = .inMemory()

/// A terminal's text field (Terminal), as the input method sees it: it takes what is inserted, and tells no caret.
final class Issue55Terminal: NSObject, IMKTextInput {
    var typed = ""
    /// Whether the input method was told the field was left (`deactivateServer`), and what went in after.
    var left = false
    var typedAfterLeft = ""

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        typed += text
        if left { typedAfterLeft += text }
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: NSNotFound) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! { nil }
    func length() -> Int { 0 }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        lineRect?.pointee = NSRect(x: 420, y: 560, width: 1, height: 18)
        return [:]
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "com.apple.Terminal" }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "issue55-terminal" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { NSRect(x: 420, y: 560, width: 1, height: 18) }
}

/// An app as macOS tells it to the input method: Terminal, the one being typed into, and Messages, the one ⌘-Tab
/// switches to. Active while frontmost (`Issue55Apps.front`).
final class Issue55App: NSRunningApplication {
    let pid: pid_t
    let id: String
    let name: String

    init(pid: pid_t, id: String, name: String) {
        self.pid = pid
        self.id = id
        self.name = name
        super.init()
    }

    override var processIdentifier: pid_t { pid }
    override var bundleIdentifier: String? { id }
    override var localizedName: String? { name }
    override var isActive: Bool { Issue55Apps.front === self }
    override var ownsMenuBar: Bool { isActive }
    override var isTerminated: Bool { false }
    override var isFinishedLaunching: Bool { true }
    override var isHidden: Bool { false }
    override var activationPolicy: NSApplication.ActivationPolicy { .regular }
}

/// Which app is frontmost, as `NSWorkspace` and `NSRunningApplication` tell it here, and the switch ⌘-Tab makes.
enum Issue55Apps {
    static let terminal = Issue55App(pid: 99_955, id: "com.apple.Terminal", name: "Terminal")
    static let messages = Issue55App(pid: 99_956, id: "com.apple.MobileSMS", name: "Messages")
    nonisolated(unsafe) static var front: Issue55App = terminal

    static func install() {
        let frontmost: @convention(block) (AnyObject) -> NSRunningApplication? = { _ in Issue55Apps.front }
        for name in ["frontmostApplication", "menuBarOwningApplication"] {
            if let method = class_getInstanceMethod(NSWorkspace.self, NSSelectorFromString(name)) {
                method_setImplementation(method, imp_implementationWithBlock(frontmost))
            }
        }
        // Looked up by process id: ours; any other as macOS has it.
        let lookupName = NSSelectorFromString("runningApplicationWithProcessIdentifier:")
        if let lookup = class_getClassMethod(NSRunningApplication.self, lookupName) {
            typealias Lookup = @convention(c) (AnyObject, Selector, pid_t) -> NSRunningApplication?
            let original = unsafeBitCast(method_getImplementation(lookup), to: Lookup.self)
            let block: @convention(block) (AnyObject, pid_t) -> NSRunningApplication? = { type, pid in
                [Issue55Apps.terminal, Issue55Apps.messages].first { $0.pid == pid } ?? original(type, lookupName, pid)
            }
            method_setImplementation(lookup, imp_implementationWithBlock(block))
        }
    }

    /// ⌘-Tab done: Messages frontmost, Terminal deactivated, as the workspace tells it.
    static func switchToMessages() {
        let old = front
        front = messages
        let center = NSWorkspace.shared.notificationCenter
        center.post(name: NSWorkspace.didDeactivateApplicationNotification, object: NSWorkspace.shared,
                    userInfo: [NSWorkspace.applicationUserInfoKey: old])
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: NSWorkspace.shared,
                    userInfo: [NSWorkspace.applicationUserInfoKey: messages])
    }
}

/// The general pasteboard, the test's named one; Paste from Other Apps: Allow; the app frontmost when a ⌘V is posted
/// reading it 50 ms later (it takes the key, then reads).
@MainActor
enum Issue55Clipboard {
    static var pasteboard: NSPasteboard!
    static var pasteKeys = 0
    static var pasteKeysAfterSwitch = 0
    static var terminalGot: [String] = []
    static var otherAppGot: [String] = []

    static func install(_ name: String) {
        pasteboard = NSPasteboard(name: NSPasteboard.Name(name))
        let general = class_getClassMethod(NSPasteboard.self, NSSelectorFromString("generalPasteboard"))!
        let generalBlock: @convention(block) (AnyObject) -> NSPasteboard = { _ in MainActor.assumeIsolated { Issue55Clipboard.pasteboard } }
        method_setImplementation(general, imp_implementationWithBlock(generalBlock))
        // `NSPasteboard.AccessBehavior.alwaysAllow` (macOS 15.4; before it, reading never asks).
        if let access = class_getInstanceMethod(NSPasteboard.self, NSSelectorFromString("accessBehavior")) {
            let accessBlock: @convention(block) (AnyObject) -> Int = { _ in 2 }
            method_setImplementation(access, imp_implementationWithBlock(accessBlock))
        }
        issue55OnPost { pointer in
            guard let pointer else { return }
            let event = Unmanaged<CGEvent>.fromOpaque(pointer).takeUnretainedValue()
            guard event.type == .keyDown, event.getIntegerValueField(.keyboardEventKeycode) == 9 else { return }  // V
            MainActor.assumeIsolated {
                let into = Issue55Apps.front
                Issue55Clipboard.pasteKeys += 1
                if into !== Issue55Apps.terminal { Issue55Clipboard.pasteKeysAfterSwitch += 1 }
                // The app frontmost takes the paste.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    MainActor.assumeIsolated {
                        let read = Issue55Clipboard.pasteboard.string(forType: .string) ?? ""
                        if into === Issue55Apps.terminal {
                            Issue55Clipboard.terminalGot.append(read)
                        } else {
                            Issue55Clipboard.otherAppGot.append(read)
                        }
                    }
                }
            }
        }
    }

    /// Whether a paste of ours is on the clipboard (`TerminalPaste.write` marks it transient).
    static var written: Bool {
        pasteboard.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) == true
    }
}

struct Issue55Report: Encodable {
    var switchedBeforePasteKey = false
    var pasteKeys = 0
    var pasteKeysAfterSwitch = 0
    var terminalGot: [String] = []
    var otherAppGot: [String] = []
    var typed = ""
    var typedAfterLeft = ""
    var clipboardAfter: String?
    var settled = false
    var busy: String?
}

@MainActor
enum Issue55Child {
    static let trigger = arguments.count > 0 ? arguments[0] : ""
    static let window = arguments.count > 1 ? arguments[1] : ""
    static let name = arguments.count > 2 ? arguments[2] : ""
    static let sourceLog = arguments.count > 3 ? arguments[3] : ""
    /// The test of the wait itself: a type-out that never ends, as one stuck would be (kept so from when the scenario's
    /// own actions have run).
    static let holdsTypingOut = arguments.count > 4 && arguments[4] == "hold-typing-out"
    static let answer = "echo one\necho two"
    static let firstLine = "echo one"
    static let command: UInt64 = 0x100000  // ⌘ (kCGEventFlagMaskCommand)

    static var controller: AllInOneIMEInputController!
    static let terminal = Issue55Terminal()
    static var report = Issue55Report()
    static var askedBefore = 0
    static var readsBefore: Int64 = 0
    static var pendingActions = 0
    static let settle: TimeInterval = 0.3
    static let maxWait: TimeInterval = 6

    struct SettleState: Equatable {
        var pasteKeys: Int
        var reads: Int
        var typed: Int
        var changeCount: Int
        var flagReads: Int64
    }

    static func say(_ line: String) {
        print(line)
        fflush(stdout)
    }

    static func sourceCount(_ marker: String) -> Int {
        ((try? String(contentsOfFile: sourceLog, encoding: .utf8)) ?? "").components(separatedBy: marker).count - 1
    }

    static func asked() -> Int { sourceCount("ASKED ") }
    static func provided() -> Int { sourceCount("PROVIDED ") }

    static func after(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        pendingActions += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                action()
                pendingActions -= 1
            }
        }
    }

    static func start() {
        // Never the user's config: the test's home.
        let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
        guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
            say("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
            exit(3)
        }
        Issue55Apps.install()
        Issue55Clipboard.install(name)
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
            say("FAIL no input controller")
            exit(3)
        }
        controller = made
        controller.clientOverride = terminal
        if window == "modifier-held" || window == "stay" { issue55Hold(command) }  // ⌘ down: ⌘-Tab on its way
        askedBefore = asked()
        readsBefore = issue55FlagReads()
        switch trigger {
        case "type-out":
            // A result answered with Type results out on: typed into the terminal, its line break pasted.
            controller.apply([.typeOut(answer)], client: terminal)
        case "insert":
            // ⏎ on a two-line row: the text goes in, pasted.
            controller.apply([.commit(answer)], client: terminal)
        default:
            say("FAIL unknown trigger \(trigger)")
            exit(2)
        }
        waitForPaste(until: Date().addingTimeInterval(20))
    }

    /// Until the paste waits: for ⌘ to be let go (written, the modifier keys asked), or for what was copied to be kept
    /// (its app asked for it); typing out, once the first line is typed.
    static func waitForPaste(until deadline: Date) {
        let lineTyped = trigger == "insert" || terminal.typed == firstLine
        let waiting: Bool
        switch window {
        case "modifier-held", "stay": waiting = lineTyped && Issue55Clipboard.written && issue55FlagReads() > readsBefore
        case "slow-copy", "too-slow-copy": waiting = lineTyped && asked() > askedBefore
        default:
            say("FAIL unknown window \(window)")
            exit(2)
        }
        if waiting {
            switchApps()
            return
        }
        guard Date() < deadline else {
            say("FAIL the paste never waited: typed \"\(terminal.typed)\", \(Issue55Clipboard.pasteKeys) ⌘V")
            exit(3)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.002) { MainActor.assumeIsolated { waitForPaste(until: deadline) } }
    }

    /// The input method told the terminal's field was left, as macOS tells it once another app has the focus.
    static func leaveField() {
        terminal.left = true
        controller.deactivateServer(terminal)
    }

    /// ⌘-Tab to Messages as the window has it (or ⌘ let go in the terminal); what happened told once it's all over.
    static func switchApps() {
        report.switchedBeforePasteKey = Issue55Clipboard.pasteKeys == 0
        switch window {
        case "modifier-held":
            Issue55Apps.switchToMessages()
            after(0.05) { issue55Hold(0) }
            after(0.3) { leaveField() }
        case "slow-copy":
            Issue55Apps.switchToMessages()
            after(0.3) { leaveField() }
        case "too-slow-copy":
            Issue55Apps.switchToMessages()
            leaveField()
        case "stay":
            after(0.05) { issue55Hold(0) }
        default:
            break
        }
        waitUntilSettled(until: Date().addingTimeInterval(maxWait))
    }

    static func currentState() -> SettleState {
        SettleState(
            pasteKeys: Issue55Clipboard.pasteKeys,
            reads: Issue55Clipboard.terminalGot.count + Issue55Clipboard.otherAppGot.count,
            typed: terminal.typed.count,
            changeCount: Issue55Clipboard.pasteboard.changeCount,
            flagReads: issue55FlagReads()
        )
    }

    /// All scheduled actions run, the copy's app finished handing over what was asked, no typing out or transient paste
    /// left, and every posted ⌘V already read by the app frontmost when it was posted.
    static var isIdle: Bool {
        pendingActions == 0
            && provided() >= asked()
            && !controller.isTypingOut
            && !Issue55Clipboard.written
            && Issue55Clipboard.terminalGot.count + Issue55Clipboard.otherAppGot.count == Issue55Clipboard.pasteKeys
    }

    /// What keeps it from being idle, in words.
    static var busy: String {
        var parts: [String] = []
        if pendingActions != 0 { parts.append("\(pendingActions) of the scenario's actions not run yet") }
        if provided() < asked() { parts.append("the copy's app still handing over what was asked") }
        if controller.isTypingOut { parts.append("still typing out") }
        if Issue55Clipboard.written { parts.append("our paste still on the clipboard") }
        if Issue55Clipboard.terminalGot.count + Issue55Clipboard.otherAppGot.count != Issue55Clipboard.pasteKeys { parts.append("a ⌘V not read yet") }
        return parts.isEmpty ? "idle, but not quiet for \(settle) s" : parts.joined(separator: ", ")
    }

    /// Reports as soon as everything is idle and quiet for `settle` (past `TerminalPaste.switchSettle`). At `deadline`
    /// it reports too, as not settled, with what was still going on: the test fails on that, whatever else was seen.
    static func waitUntilSettled(until deadline: Date, last: SettleState? = nil, quietSince: Date? = nil) {
        let now = Date()
        if holdsTypingOut, pendingActions == 0, !controller.isTypingOut {
            controller.typingTask = Task { @MainActor in try? await Task.sleep(nanoseconds: 600 * 1_000_000_000) }
        }
        if now >= deadline {
            finish(settled: false)
            return
        }
        let state = currentState()
        let since: Date?
        if isIdle {
            since = state == last ? (quietSince ?? now) : now
            if let since, now.timeIntervalSince(since) >= settle {
                finish(settled: true)
                return
            }
        } else {
            since = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            MainActor.assumeIsolated { waitUntilSettled(until: deadline, last: state, quietSince: since) }
        }
    }

    static func finish(settled: Bool) {
        report.settled = settled
        report.busy = settled ? nil : busy
        report.pasteKeys = Issue55Clipboard.pasteKeys
        report.pasteKeysAfterSwitch = Issue55Clipboard.pasteKeysAfterSwitch
        report.terminalGot = Issue55Clipboard.terminalGot
        report.otherAppGot = Issue55Clipboard.otherAppGot
        report.typed = terminal.typed
        report.typedAfterLeft = terminal.typedAfterLeft
        report.clipboardAfter = Issue55Clipboard.pasteboard.string(forType: .string)
        say("REPORT " + String(decoding: try! JSONEncoder().encode(report), as: UTF8.self))
        exit(0)
    }
}

// The input method's main thread: the app, as `runServer` has it (no IMKServer, nothing else started).
let issue55App = NSApplication.shared
issue55App.setActivationPolicy(.accessory)
DispatchQueue.main.async { MainActor.assumeIsolated { Issue55Child.start() } }
issue55App.run()
exit(0)
"""#
}
