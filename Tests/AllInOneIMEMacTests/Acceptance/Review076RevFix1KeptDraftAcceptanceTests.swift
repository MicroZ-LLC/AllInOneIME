import AllInOneIMETestSupport
import Foundation
import Testing

// Spec (0.7.6 review fix 1, item 2): a kept draft (@q typed, the field left without a click) comes back only in the SAME
// field. Where Accessibility tells no focused element (identity nil: no Accessibility permission, or a web page whose
// focus is no text element) the field can't be told again, so the draft is DROPPED when the user leaves and returns, in
// every app EXCEPT an app that tells no field (`FieldInfo.tellsNoField`: WeChat) with Accessibility granted, where nil
// is allowed and the draft comes back (README, CHANGELOG). Real, equal element identities bring it back in any app; a
// different element drops it. A key typed in another app's field drops a draft kept, even where Accessibility told no
// element there.
//
// The controller runs in a child (Sources/AllInOneIME compiled with this file's harness in main.swift's place, and a C
// stand-in for `AXIsProcessTrusted` the child switches): fields of its own, no real Accessibility, nothing typed into
// another app.

@Suite(.serialized)
struct Review076RevFix1KeptDraftAcceptanceTests {
    static let weChat = "wechat", chromium = "chromium", native = "native"

    /// Leave a draft and come back with Accessibility telling nothing (`nil`) both times. Not ("chromium", "ax") any more:
    /// since the 0.7.6 Obsidian spec an app built on Chromium or Electron with Accessibility allowed gets it back, as
    /// WeChat does (ObsidianKeptDraftAcceptanceTests); "chromium" here is Slack, told so only where it is installed.
    @Test(arguments: [
        ("native", "ax"), ("native", "noax"), ("chromium", "noax"), ("wechat", "noax"),
    ])
    func noElementToldTheDraftGoes(_ app: String, _ ax: String) throws {
        let report = try Review076RevFix1Child.run("nil:\(app):\(ax)")
        #expect(report["keptOnLeave"] == "true", "premise (the draft is kept while the field is left): \(report)")
        #expect(report["restored"] == "false" && report["kept"] == "false" && report["composing"] == "false" && report["panel"] == "false",
                "the draft came back where the field can't be told again: \(report)")
        #expect(report["typed"] == "", "nothing of the draft in the field: \(report)")
    }

    /// WeChat tells no field at all: with Accessibility granted a nil element is the field, and the draft comes back.
    @Test func weChatWithAccessibilityTheDraftComesBack() throws {
        let report = try Review076RevFix1Child.run("nil:wechat:ax")
        #expect(report["keptOnLeave"] == "true" && report["restored"] == "true" && report["input"] == "q", "\(report)")
    }

    /// Must stay: a normal app's real, equal element identities: the draft comes back.
    @Test(arguments: ["native", "chromium", "wechat"]) func theSameElementTheDraftComesBack(_ app: String) throws {
        let report = try Review076RevFix1Child.run("same:\(app):ax")
        #expect(report["keptOnLeave"] == "true" && report["restored"] == "true" && report["input"] == "q" && report["typed"] == "", "\(report)")
    }

    /// Must stay: a different element: dropped, nothing in the field.
    @Test(arguments: ["native", "chromium", "wechat"]) func anotherElementTheDraftGoes(_ app: String) throws {
        let report = try Review076RevFix1Child.run("other:\(app):ax")
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["restored"] == "false" && report["kept"] == "false" && report["composing"] == "false" && report["typed"] == "", "\(report)")
    }

    /// A draft kept with a real element; another app's controller activated where Accessibility tells no element (the
    /// early return of `watchFocus`); a key typed there drops the kept draft, which then doesn't come back.
    @Test func aKeyTypedInAnotherAppDropsTheDraftEvenWithNoElementToldThere() throws {
        let report = try Review076RevFix1Child.run("elsewhere")
        #expect(report["keptOnLeave"] == "true" && report["keptAfterSettle"] == "true", "premise: \(report)")
        #expect(report["keptAfterKey"] == "false" && report["firstRestored"] == "false", "\(report)")
    }
}

enum Review076RevFix1Child {
    struct Failure: Error, CustomStringConvertible { var description: String }
    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "; ") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("revfix1-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 90 s:\n\(output())")
        }
        let status = process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
        guard status == 0 else { throw Failure(description: "the child (\(way)) failed (\(status)):\n\(output())") }
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            values[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        guard !values.isEmpty else { throw Failure(description: "the child (\(way)) told nothing:\n\(output())") }
        return Report(values: values)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("revfix1-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubs = scratch.appendingPathComponent("Stubs.c"), stubsObject = scratch.appendingPathComponent("Stubs.o")
        try stubSource.write(to: stubs, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", stubs.path, "-o", stubsObject.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure(description: "compiling the C stubs failed") }
        let executable = scratch.appendingPathComponent("revfix1")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               extraObjects: [stubsObject.path], executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n" + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    /// Accessibility allowed or not, as the child says (`revfix1_set_ax`); no key tap; secure input off.
    static let stubSource = #"""
static volatile int revfix1_ax = 1;
void revfix1_set_ax(int allowed) { revfix1_ax = allowed; }
unsigned char AXIsProcessTrusted(void) { return revfix1_ax ? 1 : 0; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return revfix1_ax ? 1 : 0; }
unsigned char IsSecureEventInputEnabled(void) { return 0; }
"""#

    static let harness = #"""

@_silgen_name("revfix1_set_ax") func revfix1SetAX(_ allowed: Int32)

final class RF1Element: @unchecked Sendable {
    private let lock = NSLock()
    private var name: String?
    func set(_ name: String?) { lock.withLock { self.name = name } }
    var identity: FieldIdentity? { lock.withLock { name.map { FieldIdentity(element: $0 as CFString) } } }
}

final class RF1Field: NSObject, IMKTextInput {
    var document = ""
    var app: String
    init(app: String) { self.app = app }
    func insertText(_ string: Any!, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        document += text
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func selectedRange() -> NSRange { NSRange(location: (document as NSString).length, length: 0) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        let whole = document as NSString
        guard range.location != NSNotFound, NSMaxRange(range) <= whole.length else { return nil }
        return NSAttributedString(string: whole.substring(with: range))
    }
    func length() -> Int { (document as NSString).length }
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
    func bundleIdentifier() -> String! { app }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "revfix1-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { NSRect(x: 420, y: 560, width: 1, height: 18) }
}

@MainActor
enum RF1 {
    static let element = RF1Element()
    static var controller: AllInOneIMEInputController!
    static let apps = ["native": "com.apple.TextEdit", "chromium": "com.tinyspeck.slackmacgap", "wechat": "com.tencent.xinWeChat"]

    static func say(_ key: String, _ value: Any) { print("REPORT \(key)=\(value)"); fflush(stdout) }

    @discardableResult
    static func pump(_ seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002)) }
        return true
    }

    static func make() {
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { print("FAIL no controller"); exit(3) }
        controller = made
        var config = Config.default
        config.setOrder([Language.english])
        config.autocomplete = false
        config.findRaycastScripts = false
        controller.services.loadSettings = { config }
        controller.services.secureInputActive = { false }
        controller.applySettings()
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
        KeyGuard.shared.disabled = true
        _ = NSApplication.shared
        let keeper = DraftKeeper.shared
        keeper.readers.identity = { element.identity }
        keeper.readers.sourceIsOurs = { true }
        keeper.readers.distributed = NotificationCenter()
        keeper.settle = 0.01
    }

    static func second() -> AllInOneIMEInputController {
        let first = controller!
        make()
        let other = controller!
        controller = first
        return other
    }

    static func press(_ characters: String, code: UInt16, shift: Bool = false, on controller: AllInOneIMEInputController, into field: RF1Field) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [],
                                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: characters,
                                     charactersIgnoringModifiers: shift ? "2" : characters, isARepeat: false, keyCode: code)!
        if !controller.handle(event, client: field) { field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0)) }
    }

    static func draft(in field: RF1Field) {
        controller.activateServer(field)
        press("@", code: 19, shift: true, on: controller, into: field)
        press("q", code: 12, on: controller, into: field)
        pump(0.1)
    }

    static var panel: Bool { CandidatePanel.shared.isShowing }
    static var restored: Bool { !controller.session.keepsDraft && controller.composer.isComposing && panel }

    /// "<identities>:<app>:<ax>": identities nil (none told both times), same ("A" both), other ("A", then "B").
    static func leaveAndReturn(_ identities: String, app: String, ax: Bool) {
        revfix1SetAX(ax ? 1 : 0)
        make()
        let field = RF1Field(app: apps[app] ?? app)
        element.set(identities == "nil" ? nil : "A")
        draft(in: field)
        controller.deactivateServer(field)
        say("keptOnLeave", controller.session.keepsDraft)
        element.set(identities == "nil" ? nil : identities == "same" ? "A" : "B")
        controller.activateServer(field)
        pump(0.3)
        say("restored", restored)
        say("input", controller.session.panelModel().input?.text ?? "")
        say("composing", controller.composer.isComposing)
        say("kept", controller.session.keepsDraft)
        say("panel", panel)
        say("typed", field.document)
    }

    static func elsewhere() {
        revfix1SetAX(1)
        make()
        let (first, firstField, secondField) = (controller!, RF1Field(app: apps["native"]!), RF1Field(app: "com.apple.finder"))
        element.set("A")
        draft(in: firstField)
        first.deactivateServer(firstField)
        say("keptOnLeave", first.session.keepsDraft)
        let other = second()
        element.set(nil)  // Accessibility tells no element in the other app
        other.activateServer(secondField)
        pump(0.3)
        say("keptAfterSettle", first.session.keepsDraft)
        press("s", code: 1, on: other, into: secondField)
        pump(0.1)
        say("keptAfterKey", first.session.keepsDraft)
        other.deactivateServer(secondField)
        element.set("A")
        first.activateServer(firstField)
        pump(0.3)
        say("firstRestored", !first.session.keepsDraft && first.composer.isComposing && panel)
    }

    static func run(_ way: String) {
        let parts = way.components(separatedBy: ":")
        if way == "elsewhere" { elsewhere() } else if parts.count == 3 { leaveAndReturn(parts[0], app: parts[1], ax: parts[2] == "ax") }
    }
}

MainActor.assumeIsolated { RF1.run(arguments.first ?? "") }
exit(0)
"""#
}
