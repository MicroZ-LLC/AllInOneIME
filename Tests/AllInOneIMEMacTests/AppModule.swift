import CryptoKit
import Foundation

enum AppModule {
    static let name = "AppUnderTest"
    static let manyFiles = 50
    static let mainFunctions = ["printError", "option"]
    static let jobs = "\(max(2, ProcessInfo.processInfo.activeProcessorCount))"

    struct Split {
        var flags: [String] = []
        var own: [String] = []
        var app: [String] = []
    }

    struct Compiled {
        let status: Int32
        let output: String
        let folder: URL
        let objects: [String]
    }

    static func split(_ sources: [String], repository: URL) -> Split? {
        let folder = repository.appendingPathComponent("Sources/AllInOneIME")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let app = Set(files.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path))
        guard !app.isEmpty, app.isSubset(of: sources) else { return nil }
        var split = Split(app: app.sorted())
        var rest = sources.filter { !app.contains($0) }[...]
        while let next = rest.popFirst() {
            switch next {
            case "-j": rest = rest.dropFirst()
            case "-enable-actor-data-race-checks": split.flags.append(next)
            case _ where next.hasSuffix(".swift") && !next.hasPrefix("-"): split.own.append(next)
            default: return nil
            }
        }
        return split
    }

    static func compiled(_ split: Split, with start: [String], language: [String], repository: URL) throws -> Compiled {
        let main = repository.appendingPathComponent("Sources/AllInOneIME/main.swift")
        let files = split.app + start
        let arguments = language + split.flags
        return try once(try key(files + [main.path], arguments)).get {
            try CompilerTurns.of(.whole).take { _ in
                for _ in 0..<3 {
                    let before = try key(files + [main.path], arguments)
                    let made = try compile(files, functions(of: main), arguments, repository: repository)
                    if try key(files + [main.path], arguments) == before { return made }
                }
                throw Changed()
            }
        }
    }

    private static func functions(of main: URL) throws -> String {
        let text = try String(contentsOf: main, encoding: .utf8)
        return try mainFunctions.reduce(into: "import Foundation\n") { copied, name in
            guard let from = text.range(of: "\nfunc \(name)("),
                  let to = text.range(of: "\n}\n", range: from.upperBound..<text.endIndex) else { throw NoFunction(name: name) }
            let line = text[..<from.lowerBound].count { $0 == "\n" } + 2
            copied += "#sourceLocation(file: \"\(main.path)\", line: \(line))"
                + text[from.lowerBound..<to.upperBound] + "#sourceLocation()\n"
        }
    }

    static func importing(_ files: [String]) throws -> (folder: URL, files: [String]) {
        let folder = try newFolder()
        let copies = try files.map { file in
            let copy = folder.appendingPathComponent(URL(fileURLWithPath: file).lastPathComponent)
            let text = try String(contentsOfFile: file, encoding: .utf8)
            try "@testable import \(name)\n#sourceLocation(file: \"\(file)\", line: 1)\n\(text)"
                .write(to: copy, atomically: true, encoding: .utf8)
            return copy.path
        }
        return (folder, copies)
    }

    private static func compile(_ sources: [String], _ functions: String, _ arguments: [String],
                                repository: URL) throws -> Compiled {
        let copied = try newFolder().appendingPathComponent("MainFunctions.swift")
        try functions.write(to: copied, atomically: true, encoding: .utf8)
        let files = sources + [copied.path]
        let batches = try batches(of: files)
        let folder = batches.folder
        let result = try SourceCompiler.run(
            arguments + batches.arguments
                + ["-parse-as-library", "-j", jobs, "-module-name", name, "-enable-testing", "-emit-module",
                   "-emit-module-path", folder.appendingPathComponent("\(name).swiftmodule").path, "-c"] + files,
            repository: repository, timeout: 900)
        let hint = result.status != 0 && result.output.contains("in scope")
            ? "\n(a function of main.swift that the app's other files use belongs in AppModule.mainFunctions)" : ""
        return Compiled(status: result.status, output: result.output + hint, folder: folder, objects: batches.objects)
    }

    static func batches(of files: [String]) throws -> (folder: URL, arguments: [String], objects: [String]) {
        let folder = try newFolder()
        let sources = files.filter { $0.hasSuffix(".swift") }
        let objects = sources.indices.map { folder.appendingPathComponent("\($0).o").path }
        let outputs = Dictionary(uniqueKeysWithValues: zip(sources, objects.map { ["object": $0] }))
        let map = folder.appendingPathComponent("outputs.json")
        try JSONEncoder().encode(outputs).write(to: map)
        return (folder, ["-enable-batch-mode", "-output-file-map", map.path], objects)
    }

    private static func newFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-compiler-\(UUID().uuidString)", isDirectory: true)
        TestScratch.removeWithRun(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func key(_ files: [String], _ arguments: [String]) throws -> String {
        var hash = SHA256()
        for argument in arguments { hash.update(data: Data("\(argument)\0".utf8)) }
        for file in files {
            let contents = try Data(contentsOf: URL(fileURLWithPath: file))
            hash.update(data: Data("\(file)\0\(contents.count)\0".utf8))
            hash.update(data: contents)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func once(_ key: String) -> Once {
        lock.lock()
        defer { lock.unlock() }
        let once = made[key] ?? Once()
        made[key] = once
        return once
    }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var made: [String: Once] = [:]

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var result: Result<Compiled, any Error>?

        func get(_ compile: () throws -> Compiled) throws -> Compiled {
            lock.lock()
            defer { lock.unlock() }
            let known = result ?? Result { try compile() }
            result = known
            return try known.get()
        }
    }

    struct NoFunction: Error, CustomStringConvertible {
        let name: String
        var description: String { "Sources/AllInOneIME/main.swift has no function \(name) at its top level" }
    }

    struct Changed: Error, CustomStringConvertible {
        let description = "the files of Sources/AllInOneIME changed while they were compiled"
    }
}

final class CompilerTurns: Sendable {
    enum Kind { case whole, small }

    private static let whole = CompilerTurns(2)
    private static let small = CompilerTurns(4)

    private let places: DispatchSemaphore

    private init(_ count: Int) { places = DispatchSemaphore(value: count) }

    static func of(_ kind: Kind) -> CompilerTurns { kind == .whole ? whole : small }

    func take<Value>(_ work: (_ waited: TimeInterval) throws -> Value) rethrows -> Value {
        let asked = Date()
        places.wait()
        defer { places.signal() }
        return try work(Date().timeIntervalSince(asked))
    }
}
