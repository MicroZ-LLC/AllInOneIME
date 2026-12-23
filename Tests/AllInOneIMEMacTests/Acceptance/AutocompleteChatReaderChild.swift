import Foundation

enum AutocompleteChatReaderChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let report: Result<[String: String], Error> = Result { try run() }

    static func run() throws -> [String: String] {
        let scratch = TestScratch.temporary("autocomplete-chat-reader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let main = scratch.appendingPathComponent("main.swift"), system = scratch.appendingPathComponent("StandIns.swift")
        try scenarios.write(to: main, atomically: true, encoding: .utf8)
        try standIns.write(to: system, atomically: true, encoding: .utf8)
        let app = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let real = ["AXTree.swift", "RecentMessagesReader.swift"].map { app.appendingPathComponent($0).path }
        let executable = scratch.appendingPathComponent("autocomplete-chat-reader")
        let swift = try SourceCompiler.compile(repository: AuditCSource.root, sources: [main.path, system.path] + real,
                                               executable: executable, timeout: 600)
        guard swift.status == 0 else { throw Failure(description: "the reader with its stand-ins doesn't compile:\n\(swift.output)") }
        let process = Process(), output = Pipe()
        process.executableURL = executable
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let told = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(description: "the child failed:\n\(told.suffix(3000))") }
        var values: [String: String] = [:]
        for line in told.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 { values[parts[0]] = parts[1] }
        }
        return values
    }

    static let standIns = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import ApplicationServices
    import CoreGraphics
    import Foundation

    final class Clock {
        var systemUptime: Double = 100
    }
    enum ProcessInfo { nonisolated(unsafe) static let processInfo = Clock() }

    struct Node {
        var values: [String: String]
        var frame: CGRect
        var parent: Int?
        var children: [Int] = []
    }

    enum Fake {
        nonisolated(unsafe) static var nodes: [Node] = []
        nonisolated(unsafe) static var focus: Int? = 0
        nonisolated(unsafe) static var trusted = true, secure = false, process: Int32? = 77
        nonisolated(unsafe) static var used: [(kind: RecentInput.Kind, at: Double)] = []
        nonisolated(unsafe) static var asked: [(kinds: [RecentInput.Kind], within: Double)] = []
        nonisolated(unsafe) static var calls: [String] = [], timeouts: [Double] = [], looks: [(by: Double, perCall: Double)] = []
        nonisolated(unsafe) static var changes = 0, lookups = 0, perCall: Double = 0, onCall: (Int) -> Void = { _ in }

        static func token(_ node: Int) -> AXUIElement { AXUIElementCreateApplication(Int32(1000 + node)) }
        static func node(_ element: AXUIElement) -> Int? {
            var pid: pid_t = 0
            AXUIElementGetPid(element, &pid)
            return pid >= 1000 && Int(pid) - 1000 < nodes.count ? Int(pid) - 1000 : nil
        }
        static func called(_ what: String) {
            calls.append(what)
            ProcessInfo.processInfo.systemUptime += perCall
            onCall(calls.count)
        }
    }

    func AXIsProcessTrusted() -> Bool { Fake.trusted }
    @discardableResult func AXUIElementSetMessagingTimeout(_ element: AXUIElement, _ seconds: Float) -> AXError {
        Fake.timeouts.append(Double(seconds))
        return .success
    }
    @discardableResult func AXUIElementSetAttributeValue(_ element: AXUIElement, _ name: CFString, _ value: CFTypeRef) -> AXError {
        Fake.changes += 1
        return .success
    }
    @discardableResult func AXUIElementPerformAction(_ element: AXUIElement, _ name: CFString) -> AXError {
        Fake.changes += 1
        return .success
    }
    func AXUIElementCopyAttributeValue(_ element: AXUIElement, _ name: CFString, _ value: UnsafeMutablePointer<CFTypeRef?>) -> AXError {
        Fake.called(name as String)
        guard let node = Fake.node(element) else { return .invalidUIElement }
        if name as String == kAXChildrenAttribute {
            value.pointee = Fake.nodes[node].children.map(Fake.token) as CFArray
            return .success
        }
        guard let text = Fake.nodes[node].values[name as String] else { return .noValue }
        value.pointee = text as CFString
        return .success
    }

    enum FrontContextReader { static func isOwn(_ app: String) -> Bool { app.lowercased().hasPrefix("com.allinoneime.") } }
    enum ChatAppReaders { static func wakes(_ app: String?) -> Bool { app == "com.example.wakes" } }
    enum SecureInput { static var isOn: Bool { Fake.secure } }
    enum FocusedField {
        static func process(of app: String?) -> pid_t? {
            Fake.lookups += 1
            return Fake.process
        }
        static func isOwn(_ pid: pid_t) -> Bool { pid == 1 }
    }
    enum AllInOneIMEInputController {
        static let chromiumApps = ChromiumApps.Known(
            now: { 0 }, listFrameworks: { $0.path.contains("teams") ? ["MSWebView2.framework"] : [] }, onInternalVolume: { _ in true },
            helperPaths: { _ in [] }, locate: { URL(fileURLWithPath: "/Example/\($0).app") })
    }
    enum PageContextReader {
        static func boundCalls() {}
        static func frame(_ element: AXUIElement) -> CGRect? {
            Fake.called("frame")
            return Fake.node(element).map { Fake.nodes[$0].frame }
        }
    }
    enum ConversationReader {
        static func element(_ element: AXUIElement, _ name: String, by deadline: Double, perCall: Double = 0.05) -> AXUIElement? {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            if name == kAXFocusedUIElementAttribute { Fake.looks.append((deadline, perCall)) }
            Fake.called(name)
            if name == kAXFocusedUIElementAttribute { return Fake.focus.map(Fake.token) }
            return Fake.node(element).flatMap { Fake.nodes[$0].parent }.map(Fake.token)
        }
        static func string(_ element: AXUIElement, _ name: String, by deadline: Double, perCall: Double = 0.05) -> String? {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            Fake.called(name)
            return Fake.node(element).flatMap { Fake.nodes[$0].values[name] }
        }
        static func children(_ element: AXUIElement, by deadline: Double) -> [AXUIElement] {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return [] }
            Fake.called("AXChildren")
            return Fake.node(element).map { Fake.nodes[$0].children.map(Fake.token) } ?? []
        }
        static func selectsText(_ element: AXUIElement, by deadline: Double) -> Bool { false }
    }
    final class RecentInput: Sendable {
        enum Kind: Sendable { case button, wheel, key, move }
        static let shared = RecentInput()
        func used(_ kinds: [Kind], within seconds: Double) -> Bool {
            Fake.asked.append((kinds, seconds))
            let now = ProcessInfo.processInfo.systemUptime
            return Fake.used.contains { kinds.contains($0.kind) && now - $0.at < seconds }
        }
    }
    """#

    static let scenarios = #"""
    import AllInOneIMECore
    import ApplicationServices
    import Foundation
    import os

    let slack = "com.tinyspeck.slackmacgap"

    @discardableResult
    func add(_ role: String, _ frame: CGRect, under parent: Int? = nil, _ values: [String: String] = [:]) -> Int {
        Fake.nodes.append(Node(values: values.merging([kAXRoleAttribute: role]) { $1 }, frame: frame, parent: parent))
        let node = Fake.nodes.count - 1
        if let parent { Fake.nodes[parent].children.append(node) }
        return node
    }

    let window = add(kAXWindowRole, CGRect(x: 0, y: 0, width: 800, height: 800))
    let page = add("AXWebArea", CGRect(x: 0, y: 0, width: 800, height: 800), under: window)
    let pane = add("AXGroup", CGRect(x: 0, y: 0, width: 800, height: 800), under: page)
    let list = add("AXList", CGRect(x: 0, y: 0, width: 800, height: 700), under: pane)
    for index in 0..<4 {
        let frame = CGRect(x: 0, y: index * 40, width: 800, height: 40)
        let row = add("AXGroup", frame, under: list, ["AXDOMIdentifier": "message-list_170000010\(index).000100"])
        add(kAXStaticTextRole, frame, under: row, [kAXValueAttribute: "Example \(index)"])
    }
    let field = add(kAXTextAreaRole, CGRect(x: 0, y: 720, width: 800, height: 40), under: pane)
    let other = add(kAXTextAreaRole, CGRect(x: 0, y: 770, width: 800, height: 20), under: pane)
    let clock = ProcessInfo.processInfo

    func fresh() {
        (Fake.focus, Fake.trusted, Fake.secure, Fake.process) = (field, true, false, 77)
        (Fake.used, Fake.asked, Fake.calls, Fake.timeouts, Fake.looks) = ([], [], [], [], [])
        (Fake.changes, Fake.lookups, Fake.perCall, Fake.onCall) = (0, 0, 0, { _ in })
        clock.systemUptime = 100
    }

    func say(_ name: String, _ value: Any) { print("\(name)\t\(value)") }

    func read(_ name: String, app: String = slack, stopped: @escaping @Sendable () -> Bool = { false }, before: () -> Void = {}) {
        guard let reader = RecentMessagesReader.reader(for: app) else { return say(name, "no reader") }
        before()
        let messages = reader(stopped)
        say(name, messages.map(\.text).joined(separator: "|"))
        say(name + ".calls", Fake.calls.count)
        say(name + ".lookups", Fake.lookups)
    }

    fresh()
    read("whole")
    let calls = Fake.calls.count
    say("whole.changes", Fake.changes)
    say("whole.longestCall", Fake.timeouts.max() ?? -1)
    say("whole.looks", Fake.looks.map { "\((($0.by - 100) * 1000).rounded() / 1000),\($0.perCall)" }.joined(separator: "|"))
    say("whole.kinds", Set(Fake.asked.map { "\($0.kinds)" }).sorted().joined(separator: "|"))

    for (name, app) in [("own", "com.allinoneime.inputmethod.AllInOneIME"), ("own.settings", "com.AllInOneIME.Settings"),
                        ("teams", "com.microsoft.teams2"), ("lark", "com.larksuite.larkApp"), ("lark.electron", "com.electron.lark"),
                        ("lark.bytedance", "com.bytedance.lark"), ("feishu", "com.bytedance.macos.feishu"), ("wakes", "com.example.wakes")] {
        fresh()
        read(name, app: app)
        say(name + ".asked", Fake.calls.count)
    }
    say("none", RecentMessagesReader.reader(for: nil) == nil)
    for app in ["com.hnc.Discord", "net.whatsapp.WhatsApp", "com.apple.MobileSMS"] { say("reads." + app, RecentMessagesReader.reader(for: app) != nil) }

    fresh(); Fake.trusted = false; read("untrusted")
    fresh(); Fake.secure = true; read("secureInput")
    fresh(); read("stopped", stopped: { true })
    fresh(); Fake.process = nil; read("noProcess")
    fresh(); Fake.process = 1; read("ownProcess")
    fresh(); Fake.focus = nil; read("noFocus")

    func during(_ name: String, _ change: @escaping () -> Void) {
        fresh()
        Fake.perCall = 0.0005
        Fake.onCall = { if $0 == calls / 2 { change() } }
        read(name)
    }
    during("during.nothing") {}
    during("during.untrusted") { Fake.trusted = false }
    during("during.secureInput") { Fake.secure = true }
    during("during.focusMoves") { Fake.focus = other }
    during("during.focusGone") { Fake.focus = nil }
    during("during.button") { Fake.used = [(.button, clock.systemUptime)] }
    during("during.key") { Fake.used = [(.key, clock.systemUptime)] }
    during("during.wheel") { Fake.used = [(.wheel, clock.systemUptime)] }
    during("during.move") { Fake.used = [(.move, clock.systemUptime)] }

    fresh()
    Fake.used = [(.button, 99.9), (.key, 99.9)]
    read("before.asked")
    for (name, kind) in [("waiting.button", RecentInput.Kind.button), ("waiting.key", .key)] {
        fresh()
        read(name) {
            Fake.used = [(kind, 100.05)]
            clock.systemUptime = 100.1
        }
    }
    fresh()
    read("since") { clock.systemUptime = 100.1 }
    say("since.within", Fake.asked.map { String((($0.within) * 1000).rounded() / 1000) }.joined(separator: "|"))

    let halt = OSAllocatedUnfairLock(initialState: false)
    fresh()
    Fake.onCall = { if $0 == calls / 2 { halt.withLock { $0 = true } } }
    read("stoppedDuring", stopped: { halt.withLock { $0 } })
    say("stoppedDuring.at", calls / 2)

    var later: [String] = []
    for at in 1..<calls {
        fresh()
        halt.withLock { $0 = false }
        Fake.onCall = { if $0 == at { halt.withLock { $0 = true } } }
        let messages = RecentMessagesReader.reader(for: slack)?({ halt.withLock { $0 } }) ?? []
        if !messages.isEmpty || Fake.calls.count > at + 1 { later.append("\(at): \(Fake.calls.count) calls, \(messages.count) messages") }
    }
    say("stoppedAnywhere", later.prefix(3).joined(separator: "; "))

    var late: [String] = [], partly = 0
    for step in 1...60 {
        fresh()
        Fake.perCall = Double(step) * 0.001
        let messages = (RecentMessagesReader.reader(for: slack)?({ false }) ?? []).map(\.text)
        let whole = (0..<4).map { "Example \($0)" }
        if (1..<4).contains(messages.count) { partly += 1 }
        if messages != Array(whole.suffix(messages.count)) { late.append("step \(step): \(messages)") }
        if clock.systemUptime > 100.24 + 2 * Fake.perCall { late.append("step \(step): \(clock.systemUptime - 100) s") }
    }
    say("slow.wrong", late.prefix(3).joined(separator: "; "))
    say("slow.partly", partly)

    for (name, seconds) in [("lateLook.inTime", 0.22), ("lateLook.tooLate", 0.25)] {
        fresh()
        Fake.onCall = { if $0 == calls - 1 { clock.systemUptime = 100 + seconds } }
        read(name)
    }
    """#
}
