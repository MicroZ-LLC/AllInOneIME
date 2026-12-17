import Foundation

/// Compiles app sources into a test child using the libraries built by SwiftPM.
///
/// A few compiles at a time (`turns`), each timed from its own start. The suites that compile a child (some 35) start
/// together, each on its first test, and the compiles of the whole app among them use every core (`-j`): all at once,
/// with the machine busy besides (CI's other tests, another checkout's build), a compile timed from when it was asked
/// for waited on all the others, and a harness of a few files failed at its 60 or 90 seconds ("timed out: swiftc";
/// reproduced: every suite's compile timed out, the 900-second ones too). Two compiles of the whole app already keep
/// every core busy; more at once only make each slower. A compile that waited for its turn says so when it times out.
public enum SourceCompiler {
    private static let turns = DispatchSemaphore(value: 2)

    public static func compile(repository: URL, sources: [String], extraObjects: [String] = [],
                               executable: URL, parseAsLibrary: Bool = false,
                               timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let products = try productsDirectory(repository: repository)
        let modules = FileManager.default.fileExists(atPath: products.appendingPathComponent("Modules").path)
            ? products.appendingPathComponent("Modules") : products
        let thirdParty = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? repository.appendingPathComponent("ThirdParty")
        let rimeLib = thirdParty.appendingPathComponent("librime/dist/lib")
        let testingFrameworks = URL(fileURLWithPath: try platformPath(repository: repository))
            .appendingPathComponent("Developer/Library/Frameworks")
        var arguments = ["swiftc", "-swift-version", "5"]
        if parseAsLibrary {
            arguments.append("-parse-as-library")
        } else {
            arguments += ["-j", "\(max(2, ProcessInfo.processInfo.activeProcessorCount))"]
        }
        arguments += ["-I", modules.path, "-I", repository.appendingPathComponent("Core/Sources/CRime").path,
                      "-L", rimeLib.path, "-lrime", "-Xlinker", "-rpath", "-Xlinker", rimeLib.path,
                      "-F", testingFrameworks.path, "-Xlinker", "-rpath", "-Xlinker", testingFrameworks.path]
        let frameworks = ["AppKit", "InputMethodKit", "Carbon", "AVFoundation", "Speech", "EventKit", "SwiftUI", "Testing"]
        for framework in frameworks {
            arguments += ["-framework", framework]
        }
        arguments += ["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"]
        arguments += sources + (try secureInputOff(for: sources, repository: repository)) + extraObjects
            + (try libraryObjects(in: products)) + ["-o", executable.path]
        Scratch.removeAtExit(executable)
        try copyCoreResources(from: products, besides: executable)
        let asked = Date()
        turns.wait()
        defer { turns.signal() }
        return try run(arguments, repository: repository, timeout: timeout, waited: Date().timeIntervalSince(asked))
    }

    /// The SDK's platform folder (for Swift Testing's frameworks), asked of xcrun once for every compile: asked by each
    /// at once, its 30 seconds ran out too on a busy machine.
    private static func platformPath(repository: URL) throws -> String {
        try platform.withLock { known in
            if let known { return known }
            let asked = try run(["--show-sdk-platform-path"], repository: repository, timeout: 30)
            guard asked.status == 0 else { throw CompileError(asked.output) }
            let path = asked.output.trimmingCharacters(in: .whitespacesAndNewlines)
            known = path
            return path
        }
    }
    private static let platform = Remembered<String>()

    /// A child compiled from the input method's SecureInput.swift is told secure input is off (`SecureInput.probe`) as
    /// it starts, before its main.swift: the Mac that runs the tests may hold secure input itself (the Mac mini's lock
    /// screen took it on 2026-12-16 and kept it, and the children's controllers handed their keys on), and a child's
    /// fields are its own. A child that wants it on sets it itself (the probe, or its session's `secureInputActive`).
    /// A C initializer calls the Swift that sets it: no Swift runs before main.swift. Written and compiled once.
    private static func secureInputOff(for sources: [String], repository: URL) throws -> [String] {
        guard sources.contains(where: { $0.hasSuffix("/Sources/AllInOneIME/SecureInput.swift") }) else { return [] }
        return try secureInputOffFiles.withLock { made in
            if let made { return made }
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("source-compiler-secure-input-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let swift = folder.appendingPathComponent("SecureInputOff.swift")
            let initializer = folder.appendingPathComponent("SecureInputOff.c")
            let object = folder.appendingPathComponent("SecureInputOff.o")
            Scratch.removeAtExit(object)
            try """
                @_cdecl("allinoneime_tests_secure_input_off")
                public func allinoneimeTestsSecureInputOff() { SecureInput.probe = { nil } }

                """.write(to: swift, atomically: true, encoding: .utf8)
            try """
                void allinoneime_tests_secure_input_off(void);
                __attribute__((constructor)) static void off(void) { allinoneime_tests_secure_input_off(); }

                """.write(to: initializer, atomically: true, encoding: .utf8)
            let clang = try run(["clang", "-c", initializer.path, "-o", object.path], repository: repository,
                                timeout: 60)
            guard clang.status == 0 else {
                throw CompileError("compiling \(initializer.lastPathComponent):\n\(clang.output)")
            }
            made = [swift.path, object.path]
            return [swift.path, object.path]
        }
    }
    private static let secureInputOffFiles = Remembered<[String]>()

    /// A value worked out once, by the first compile that wants it, while the others wait.
    private final class Remembered<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value?

        func withLock<T>(_ body: (inout Value?) throws -> T) rethrows -> T {
            lock.lock()
            defer { lock.unlock() }
            return try body(&value)
        }
    }

    /// The core's resources (its English words: `CoreResources` in the core) beside the child, as SwiftPM puts them
    /// beside the binaries it builds: without them the child would know no English word.
    private static func copyCoreResources(from products: URL, besides executable: URL) throws {
        let fm = FileManager.default
        let resources = products.appendingPathComponent("AllInOneIME-Core_AllInOneIMECore.bundle")
        let copy = executable.deletingLastPathComponent().appendingPathComponent(resources.lastPathComponent)
        guard fm.fileExists(atPath: resources.path), !fm.fileExists(atPath: copy.path) else { return }
        try fm.copyItem(at: resources, to: copy)
    }

    private static func productsDirectory(repository: URL) throws -> URL {
        let build = repository.appendingPathComponent(".build")
        // SwiftPM holds its build lock until the tests exit, so asking it for --show-bin-path here would deadlock.
        let testBundle = Bundle.allBundles.first { $0.bundleURL.lastPathComponent == "AllInOneIMEMacTests.xctest" }
        let candidates = [testBundle?.bundleURL.deletingLastPathComponent(),
                          build.appendingPathComponent("debug").resolvingSymlinksInPath(),
                          build.appendingPathComponent("out/Products/Debug")].compactMap { $0 }
        for candidate in candidates {
            let entries = try? FileManager.default.contentsOfDirectory(at: candidate, includingPropertiesForKeys: nil)
            if entries?.contains(where: { $0.pathExtension == "o" || $0.pathExtension == "build" }) == true {
                return candidate
            }
        }
        throw CompileError("no build products found in \(candidates.map(\.path).joined(separator: ", "))")
    }

    private static func libraryObjects(in products: URL) throws -> [String] {
        let fm = FileManager.default
        let entries = try fm.contentsOfDirectory(at: products, includingPropertiesForKeys: nil)
            .sorted { $0.path < $1.path }
        var objects = entries.filter { $0.pathExtension == "o" }.map(\.path)
        let aggregates = Set(entries.filter { $0.pathExtension == "o" }
            .map { $0.deletingPathExtension().lastPathComponent })
        for folder in entries where folder.pathExtension == "build" {
            let module = folder.deletingPathExtension().lastPathComponent
            if aggregates.contains(module) || module.hasSuffix("Tests") ||
                fm.isExecutableFile(atPath: products.appendingPathComponent(module).path) { continue }
            let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            objects += files.filter { $0.pathExtension == "o" }.map(\.path).sorted()
        }
        guard !objects.isEmpty else { throw CompileError("no library objects in \(products.path)") }
        return objects
    }

    private static func run(_ arguments: [String], repository: URL, timeout: TimeInterval,
                            waited: TimeInterval = 0) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-compiler-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        // swiftc's own temporary files (TemporaryDirectory.*, which it left behind) in a folder removed with the log.
        let driverTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-compiler-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: driverTemp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: driverTemp) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["TMPDIR": driverTemp.path + "/"]) { $1 }
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            let turn = waited >= 1 ? ", after waiting \(Int(waited)) s for its turn" : ""
            throw CompileError("timed out: \(arguments.prefix(2).joined(separator: " ")) (\(Int(timeout)) s\(turn))\n"
                               + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    /// The folders the compiled children were written to, removed when the test process exits: each is a harness
    /// compiled from the sources (10 to 54 MB), made once per suite and run by its tests until the end, and they were
    /// never removed (246,000 test folders filled the Mac mini's disk, 2026-11-16). Only a folder directly in the
    /// temporary directory, never the temporary directory itself.
    private final class Scratch: @unchecked Sendable {
        static let shared = Scratch()
        private let lock = NSLock()
        private var folders: Set<String> = []
        private var registered = false

        static func removeAtExit(_ executable: URL) {
            let folder = executable.deletingLastPathComponent().standardizedFileURL
            let temporary = FileManager.default.temporaryDirectory.standardizedFileURL
            guard folder.deletingLastPathComponent().path == temporary.path, folder.path != temporary.path else { return }
            shared.lock.lock()
            defer { shared.lock.unlock() }
            shared.folders.insert(folder.path)
            if !shared.registered {
                shared.registered = true
                atexit { Scratch.shared.removeAll() }
            }
        }

        private func removeAll() {
            lock.lock()
            let all = folders
            lock.unlock()
            for folder in all { try? FileManager.default.removeItem(atPath: folder) }
        }
    }

    private struct CompileError: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
