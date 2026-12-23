import AllInOneIMETestSupport
import Foundation

enum CatalystChatChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    struct Request: Codable {
        var app: String
        var nodes: [ChatElement.Node]
    }

    struct Report: Codable, CustomStringConvertible {
        var refusal: String?
        var name: String?
        var messages: [String]
        var latestIsYours: Bool
        var typingName: String?
        var typing: String?

        var description: String { "\(messages)\nfor the typing language: \(typing ?? "nothing")\n\(refusal ?? "not refused")" }
    }

    private static let compiled = Result { try compile() }

    static func read<Window: ChatWindow>(_ window: Window) throws -> Report {
        let request = try JSONEncoder().encode(Request(app: Window.app, nodes: window.element.nodes)).base64EncodedString()
        let home = TestScratch.temporary("catalyst-chat-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let settings = ["HOME=\(home.path)", "CFFIXED_USER_HOME=\(home.path)", "AWS_CONFIG_FILE=/nonexistent", "AWS_SHARED_CREDENTIALS_FILE=/nonexistent"]
        let result = try PinyinLineRender.command(URL(fileURLWithPath: "/usr/bin/env"), settings + [try compiled.get().path, request], timeout: 90)
        guard result.status == 0, let line = result.output.split(separator: "\n").first(where: { $0.hasPrefix("READ ") }) else {
            throw Failure(description: "the app's reader told nothing (\(result.status)):\n\(result.output)")
        }
        return try JSONDecoder().decode(Report.self, from: Data(line.dropFirst("READ ".count).utf8))
    }

    private static func compile() throws -> URL {
        let files = FileManager.default, sources = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let folder = TestScratch.temporary("catalyst-chat-child-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let main = folder.appendingPathComponent("main.swift"), executable = folder.appendingPathComponent("catalyst-chat")
        let standIns = folder.appendingPathComponent("StandIns.c"), object = folder.appendingPathComponent("StandIns.o")
        try program.write(to: main, atomically: true, encoding: .utf8)
        try ObsidianChild.stubs.write(to: standIns, atomically: true, encoding: .utf8)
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
    }

    struct Report: Codable {
        var refusal: String?
        var name: String?
        var messages: [String] = []
        var latestIsYours = false
        var typingName: String?
        var typing: String?
    }

    func fail(_ why: String) -> Never {
        print("FAILED \(why)")
        exit(3)
    }

    func holdTheClock() {
        let uptime = #selector(getter: ProcessInfo.systemUptime), now = ProcessInfo.processInfo.systemUptime
        guard let method = class_getInstanceMethod(object_getClass(ProcessInfo.processInfo), uptime) else { fail("no clock to hold") }
        let told: @convention(block) (AnyObject) -> TimeInterval = { _ in now }
        method_setImplementation(method, imp_implementationWithBlock(told))
        guard ProcessInfo.processInfo.systemUptime == now else { fail("the clock goes on") }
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

    func report(_ app: String, _ reader: () throws -> FrontContext?) -> Report {
        var report = Report()
        do {
            if let context = try reader(), case let .conversation(name, messages, _) = context.source {
                (report.name, report.messages, report.latestIsYours) = (name, messages, context.latestIsYours)
            }
        } catch {
            report.refusal = "\(error)"
        }
        let typing = ConversationReader.read(app: app, parts: [.title, .messages])
        (report.typingName, report.typing) = (typing.name, typing.messages)
        return report
    }

    guard let text = CommandLine.arguments.last, let data = Data(base64Encoded: text),
          let request = try? JSONDecoder().decode(Request.self, from: data) else { fail("no chat given") }
    MainActor.assumeIsolated {
        let process = dock()
        holdTheClock()
        tell(request.app, runsAs: process)
        put(request.nodes, pid: process.processIdentifier)
        guard let reader = FrontContextReader.reader(for: request.app) else { fail("no reader for \(request.app)") }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let told = try? JSONEncoder().encode(report(request.app, reader)) else { fail("the report can't be told") }
            print("READ " + String(decoding: told, as: UTF8.self))
            exit(0)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(60))
        fail("not read within a minute")
    }
    """#
}
