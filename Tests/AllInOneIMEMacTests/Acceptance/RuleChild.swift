import AllInOneIMETestSupport
import Foundation
import Testing

struct RuleChild: Sendable {
    struct Failure: Error, CustomStringConvertible { let description: String }

    private let compiled: Result<URL, Error>

    init(of sources: String..., program: String) { compiled = Result { try Self.compile(sources, program) } }

    func holds(_ scenario: String, _ argument: String = "-", sourceLocation: SourceLocation = #_sourceLocation) throws {
        let result = try PinyinLineRender.command(try compiled.get(), [scenario, argument], timeout: 60)
        let lines = result.output.split(separator: "\n").map(String.init)
        guard result.status == 0, lines.contains("DONE") else {
            throw Failure(description: "the child (\(scenario) \(argument)) didn't finish (\(result.status)):\n\(result.output)")
        }
        let misses = lines.filter { $0.hasPrefix("MISS ") }.map { String($0.dropFirst(5)) }
        #expect(misses.isEmpty, "\(misses.joined(separator: "\n"))", sourceLocation: sourceLocation)
    }

    private static func compile(_ names: [String], _ program: String) throws -> URL {
        let folder = TestScratch.temporary("rule-child-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let main = folder.appendingPathComponent("main.swift"), executable = folder.appendingPathComponent("child")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = names.map { AuditCSource.root.appendingPathComponent("Sources/AllInOneIME/\($0)").path }
        let built = try SourceCompiler.compile(repository: AuditCSource.root, sources: sources + [main.path], executable: executable, timeout: 300)
        guard built.status == 0 else { throw Failure(description: "compiling \(names.joined(separator: ", ")):\n\(built.output)") }
        return executable
    }

    static let reporting = #"""
    var misses: [String] = []
    func expect(_ ok: Bool, _ what: @autoclosure () -> String) { if !ok { misses.append(what()) } }
    func run(_ scenarios: [String: (String) -> Void]) {
        guard let scenario = scenarios[CommandLine.arguments[1]] else { fatalError("no scenario \(CommandLine.arguments[1])") }
        scenario(CommandLine.arguments[2])
        for miss in misses { print("MISS " + miss.replacingOccurrences(of: "\n", with: " ")) }
        print("DONE")
    }
    """#
}
