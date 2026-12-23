import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct KeptResultFieldAcceptanceTests {
    @Test func aFieldAccessibilityTellsNothingAboutGivesNoTicketInAnOrdinaryApp() throws {
        let report = try KeptResultFieldChild.run("ordinary")
        #expect(report["composing"] == "true", "premise: \(report)")
        #expect(report["ticket"] == "none", "the caret alone named a field, so the last result could open in another: \(report)")
    }

    @Test func withoutAccessibilityTrustedWeChatGivesNoTicketEither() throws {
        let report = try KeptResultFieldChild.run("wechat-untrusted")
        #expect(report["composing"] == "true", "premise: \(report)")
        #expect(report["ticket"] == "none", "\(report)")
    }

    @Test func weChatTellsNoChatSoItGivesNoTicket() throws {
        let report = try KeptResultFieldChild.run("wechat")
        #expect(report["composing"] == "true", "premise: \(report)")
        #expect(report["ticket"] == "none", "the caret is the same in every empty chat, so another chat would show the result: \(report)")
    }

    static let harness = #"""

    @MainActor
    enum KeptResultField {
        static func typed(in app: String, trusted: Bool) {
            KeptDrafts.make()
            KeptDrafts.element.set(nil)
            DraftKeeper.shared.readers.trusted = { trusted }
            let field = OffMainField()
            field.app = app
            KeptDrafts.draft(in: field)
            OffMain.pump(0.3)
            let controller = OffMain.controller!
            OffMain.say("composing", controller.composer.isComposing)
            let ticket = toldTicket(controller.composer)
            OffMain.say("ticket", ticket.map { $0.element == nil ? "caret" : "element" } ?? "none")
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "ordinary": typed(in: "com.example.offmain", trusted: true)
            case "wechat-untrusted": typed(in: "com.tencent.xinWeChat", trusted: false)
            case "wechat": typed(in: "com.tencent.xinWeChat", trusted: true)
            default: return false
            }
            return true
        }
    }

    MainActor.assumeIsolated {
        guard KeptResultField.run(arguments.first ?? "") else {
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#

    static let ticketReader = """
        @testable import AllInOneIMECore

        func toldTicket(_ composer: Composer) -> FieldTicket? { composer.replyState.kept.ticket }

        """
}

private enum KeptResultFieldChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String) throws -> [String: String] {
        let home = TestScratch.temporary("keptfield-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let log = TestScratch.temporary("keptfield-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = try compiled.get()
        process.arguments = [way]
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            throw Failure(description: "the child (\(way)) didn't finish in 90 s")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard process.terminationStatus == 0 else {
            throw Failure(description: "the child (\(way)) failed (\(process.terminationStatus)):\n\(output)")
        }
        var report: [String: String] = [:]
        for line in output.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            report[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        return report
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("keptfield-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let harnesses = KeptDraftControllerTests.harness + KeptResultFieldAcceptanceTests.harness + ControllerOffMainChild.harness
        try (String(main[..<cut.upperBound]) + harnesses).write(to: mainFile, atomically: true, encoding: .utf8)
        let reader = scratch.appendingPathComponent("ToldTicket.swift")
        try KeptResultFieldAcceptanceTests.ticketReader.write(to: reader, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("keptfield")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path, reader.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }
}
