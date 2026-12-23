import AllInOneIMETestSupport
import Foundation

enum CatalystChatChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    struct Request: Codable {
        var app: String
        var nodes: [ChatElement.Node]
        var unanswered: Int32
    }

    struct Report: Codable, CustomStringConvertible {
        var refusal: String?
        var name: String?
        var messages: [String]
        var latestIsYours: Bool
        var request: String?
        var typingName: String?
        var typing: String?
        var seconds: TimeInterval
        var budget: TimeInterval

        var description: String { "\(messages)\nfor the typing language: \(typing ?? "nothing")\n\(refusal ?? "not refused")" }
    }

    private static let compiled = Result { try compile(program, named: "catalyst-chat") }

    static func read<Window: ChatWindow>(_ window: Window, in app: String = Window.app, unanswered: Int32 = 0) throws -> Report {
        let asked = Request(app: app, nodes: window.element.nodes, unanswered: unanswered)
        return try ask(try compiled.get(), asked)
    }

    static func ask<Asked: Encodable, Told: Decodable>(_ child: URL, _ asked: Asked) throws -> Told {
        let request = try JSONEncoder().encode(asked).base64EncodedString()
        let home = TestScratch.temporary("\(child.lastPathComponent)-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let settings = ["HOME=\(home.path)", "CFFIXED_USER_HOME=\(home.path)", "AWS_CONFIG_FILE=/nonexistent", "AWS_SHARED_CREDENTIALS_FILE=/nonexistent"]
        let result = try PinyinLineRender.command(URL(fileURLWithPath: "/usr/bin/env"), settings + [child.path, request], timeout: 90)
        guard result.status == 0, let line = result.output.split(separator: "\n").first(where: { $0.hasPrefix("READ ") }) else {
            throw Failure(description: "the app's reader told nothing (\(result.status)):\n\(result.output)")
        }
        return try JSONDecoder().decode(Told.self, from: Data(line.dropFirst("READ ".count).utf8))
    }

    static func compile(_ program: String, named name: String) throws -> URL {
        let files = FileManager.default, sources = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let folder = TestScratch.temporary("\(name)-child-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let main = folder.appendingPathComponent("main.swift"), executable = folder.appendingPathComponent(name)
        let standIns = folder.appendingPathComponent("StandIns.c"), object = folder.appendingPathComponent("StandIns.o")
        try program.write(to: main, atomically: true, encoding: .utf8)
        try (ObsidianChild.stubs + LarkWebAreaWaitChild.stubs).write(to: standIns, atomically: true, encoding: .utf8)
        let clang = try PinyinLineRender.command(URL(fileURLWithPath: "/usr/bin/xcrun"), ["clang", "-c", "-w", standIns.path, "-o", object.path], timeout: 60)
        guard clang.status == 0 else { throw Failure(description: "compiling the stand-ins for Accessibility:\n\(clang.output)") }
        let app = try files.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let built = try SourceCompiler.compile(repository: AuditCSource.root, sources: [main.path] + app, extraObjects: [object.path],
                                               executable: executable, timeout: 900)
        guard built.status == 0 else { throw Failure(description: "compiling the app's readers:\n\(built.output)") }
        return executable
    }

    private static let program = #"""
    import AllInOneIMECore
    import AppKit
    import ApplicationServices
    import ObjectiveC

    @_silgen_name("aio_ax_put_value") func putValue(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: CFTypeRef?)
    @_silgen_name("aio_ax_put_pid") func putPid(_ element: UnsafePointer<CChar>, _ pid: Int32)
    @_silgen_name("aio_ax_fail") func leaveUnanswered(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ times: Int32)

    struct Node: Codable {
        var depth: Int
        var role: String
        var subrole: String
        var strings: [String: String]
        var frame: CGRect
        var focused: Bool
    }

    struct Request: Codable {
        var app: String
        var nodes: [Node]
        var unanswered: Int32
    }

    struct Report: Codable {
        var refusal: String?
        var name: String?
        var messages: [String] = []
        var latestIsYours = false
        var request: String?
        var typingName: String?
        var typing: String?
        var seconds: TimeInterval = 0
        var budget = FrontContextReader.budget
    }

    func fail(_ why: String) -> Never {
        print("FAILED \(why)")
        exit(3)
    }

    func printError(_ message: String) { FileHandle.standardError.write(Data((message + "\n").utf8)) }

    func option(_ name: String, in arguments: [String]) -> String? { nil }

    final class HeldClock: @unchecked Sendable {
        static let shared = HeldClock(), reader = "the reader"
        private let lock = NSLock()
        private var time = ProcessInfo.processInfo.systemUptime

        var now: TimeInterval { lock.withLock { time } }

        func hold() {
            let uptime = #selector(getter: ProcessInfo.systemUptime), sleep = #selector(Thread.sleep(forTimeInterval:))
            guard let telling = class_getInstanceMethod(object_getClass(ProcessInfo.processInfo), uptime),
                  let sleeping = class_getClassMethod(Thread.self, sleep) else { fail("no clock to hold") }
            let told: @convention(block) (AnyObject) -> TimeInterval = { _ in HeldClock.shared.now }
            let slept: @convention(block) (AnyObject, TimeInterval) -> Void = { _, seconds in HeldClock.shared.sleep(seconds) }
            method_setImplementation(telling, imp_implementationWithBlock(told))
            method_setImplementation(sleeping, imp_implementationWithBlock(slept))
            guard ProcessInfo.processInfo.systemUptime == now else { fail("the clock goes on") }
        }

        private func sleep(_ seconds: TimeInterval) {
            guard Thread.current.name == Self.reader else {
                usleep(UInt32(max(0, seconds) * 1_000_000))
                return
            }
            lock.withLock { time += max(0, seconds) }
        }
    }

    func dock() -> NSRunningApplication {
        for _ in 0..<500 {
            if let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first { return dock }
            usleep(10_000)
        }
        fail("no process to stand for the chat app")
    }

    func tell(_ app: String, runsAs process: NSRunningApplication) {
        let type: AnyClass = NSRunningApplication.self, name = #selector(NSRunningApplication.runningApplications(withBundleIdentifier:))
        guard let method = class_getClassMethod(type, name) else { fail("no list of the running apps") }
        typealias List = @convention(c) (AnyObject, Selector, NSString) -> NSArray
        let real = unsafeBitCast(method_getImplementation(method), to: List.self)
        let told: @convention(block) (AnyObject, NSString) -> NSArray = { type, id in
            (id as String) == app ? NSArray(object: process) : real(type, name, id)
        }
        method_setImplementation(method, imp_implementationWithBlock(told))
    }

    func put(_ nodes: [Node], pid: pid_t) {
        var above: [Int] = [], parents: [Int?] = [], children = [[Int]](repeating: [], count: nodes.count)
        for (index, node) in nodes.enumerated() {
            while let last = above.last, nodes[last].depth >= node.depth { above.removeLast() }
            parents.append(above.last)
            if let parent = above.last { children[parent].append(index) }
            above.append(index)
        }
        for (index, node) in nodes.enumerated() {
            let element = "chat-\(index)"
            var origin = node.frame.origin, size = node.frame.size
            putPid(element, pid)
            putValue(element, "AXRole", node.role as NSString)
            if !node.subrole.isEmpty { putValue(element, "AXSubrole", node.subrole as NSString) }
            for (name, text) in node.strings { putValue(element, name, text as NSString) }
            putValue(element, "AXPosition", AXValueCreate(.cgPoint, &origin))
            putValue(element, "AXSize", AXValueCreate(.cgSize, &size))
            putValue(element, "AXParent", (parents[index].map { "chat-\($0)" } ?? "app:\(pid)") as NSString)
            putValue(element, "AXChildren", children[index].map { "chat-\($0)" as NSString } as NSArray)
            if node.focused { putValue("app:\(pid)", "AXFocusedUIElement", element as NSString) }
            if node.role == "AXWindow" { putValue("app:\(pid)", "AXFocusedWindow", element as NSString) }
        }
    }

    func whatAReplyAsks(with context: FrontContext) -> String? {
        let composer = Composer(engine: LatinEngine(), actionKey: .enter)
        (composer.commands, composer.readsFrontContext) = (Command.catalog([]), { true })
        func press(_ code: UInt16, _ characters: String) -> [Composer.Effect] {
            composer.handleKeyDown(KeyEvent(keyCode: code, characters: characters)).effects
        }
        for letter in "@reply" { _ = press(0, String(letter)) }
        for case let .readFrontContext(id) in press(VirtualKey.tab, "\t") + press(VirtualKey.returnKey, "\r") {
            _ = composer.frontContextRead(context, id: id)
        }
        for case let .startCommand(_, input, _) in press(VirtualKey.returnKey, "\r") { return input }
        return nil
    }

    func report(_ app: String, _ read: () throws -> FrontContext?) -> Report {
        var report = Report()
        let start = HeldClock.shared.now
        do {
            if let context = try read(), case let .conversation(name, messages, _) = context.source {
                (report.name, report.messages, report.latestIsYours) = (name, messages, context.latestIsYours)
                report.request = whatAReplyAsks(with: context)
            }
        } catch {
            report.refusal = "\(error)"
        }
        report.seconds = HeldClock.shared.now - start
        let typing = ConversationReader.read(app: app, parts: [.title, .messages])
        (report.typingName, report.typing) = (typing.name, typing.messages)
        return report
    }

    guard let text = CommandLine.arguments.last, let data = Data(base64Encoded: text),
          let request = try? JSONDecoder().decode(Request.self, from: data) else { fail("no chat given") }
    MainActor.assumeIsolated {
        let process = dock()
        HeldClock.shared.hold()
        tell(request.app, runsAs: process)
        put(request.nodes, pid: process.processIdentifier)
        leaveUnanswered("app:\(process.processIdentifier)", "AXFocusedUIElement", request.unanswered)
        guard let read = FrontContextReader.reader(for: request.app) else { fail("no reader for \(request.app)") }
        let thread = Thread {
            guard let told = try? JSONEncoder().encode(report(request.app, read)) else { fail("the report can't be told") }
            print("READ " + String(decoding: told, as: UTF8.self))
            exit(0)
        }
        (thread.name, thread.qualityOfService) = (HeldClock.reader, .userInitiated)
        thread.start()
        RunLoop.main.run(until: Date().addingTimeInterval(60))
        fail("not read within a minute")
    }
    """#
}
