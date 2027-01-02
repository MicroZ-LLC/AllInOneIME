import Foundation

public enum SourceCompiler {
    public static func compile(repository: URL, sources: [String], extraObjects: [String] = [],
                               executable: URL, parseAsLibrary: Bool = false,
                               timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let products = try productsDirectory(repository: repository)
        TestScratch.removeWithSuite(executable.deletingLastPathComponent())
        try copyCoreResources(from: products, besides: executable)
        let mode = parseAsLibrary ? ["-parse-as-library"] : ["-j", AppModule.jobs]
        let start = try atStart(for: sources, repository: repository)
        let end = extraObjects + (try libraryObjects(in: products)) + ["-o", executable.path]
        let link = try linking(repository: repository)
        let language = try language(repository: repository, products: products)
        guard let split = AppModule.split(sources, repository: repository) else {
            let files = withCompanions(sources) + start.swift
            let whole = files.count >= AppModule.manyFiles
            let batches = whole ? try AppModule.batches(of: files) : nil
            defer { batches.map { try? FileManager.default.removeItem(at: $0.folder) } }
            return try CompilerTurns.of(whole ? .whole : .small).take { waited in
                try run(language + mode + (batches?.arguments ?? []) + link + files + start.objects + end,
                        repository: repository, timeout: timeout, waited: waited)
            }
        }
        let app = try AppModule.compiled(split, with: start.swift, language: language, repository: repository)
        guard app.status == 0 else { return (app.status, app.output) }
        let own = try AppModule.importing(split.own)
        defer { try? FileManager.default.removeItem(at: own.folder) }
        return try CompilerTurns.of(.small).take { waited in
            try run(language + split.flags + mode + ["-I", app.folder.path] + link + own.files + app.objects + start.objects + end,
                    repository: repository, timeout: timeout, waited: waited)
        }
    }

    private static func language(repository: URL, products: URL) throws -> [String] {
        let modules = FileManager.default.fileExists(atPath: products.appendingPathComponent("Modules").path)
            ? products.appendingPathComponent("Modules") : products
        return ["swiftc", "-swift-version", "5", "-I", modules.path, "-I", try CoreCheckout.file("Sources/CRime").path,
                "-F", try testingFrameworks(repository: repository).path]
    }

    private static func linking(repository: URL) throws -> [String] {
        let thirdParty = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? repository.appendingPathComponent("ThirdParty")
        let rimeLib = thirdParty.appendingPathComponent("librime/dist/lib")
        let testing = try testingFrameworks(repository: repository)
        let frameworks = ["AppKit", "InputMethodKit", "Carbon", "AVFoundation", "Speech", "EventKit", "SwiftUI", "Testing"]
        return ["-L", rimeLib.path, "-lrime", "-Xlinker", "-rpath", "-Xlinker", rimeLib.path,
                "-Xlinker", "-rpath", "-Xlinker", testing.path]
            + frameworks.flatMap { ["-framework", $0] } + ["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"]
    }

    private static func testingFrameworks(repository: URL) throws -> URL {
        URL(fileURLWithPath: try platformPath(repository: repository)).appendingPathComponent("Developer/Library/Frameworks")
    }

    static func withCompanions(_ sources: [String]) -> [String] {
        guard let panel = sources.first(where: { $0.hasSuffix("/Sources/AllInOneIME/CandidatePanel.swift") }) else { return sources }
        let folder = URL(fileURLWithPath: panel).deletingLastPathComponent()
        let companions = ["CandidatePanel+Magnify.swift", "CandidatePanel+Icons.swift", "CandidatePanel+RowParts.swift", "CandidatePanel+Drawing.swift", "CandidatePanel+Pills.swift",
                          "CandidatePanel+SettingsButton.swift", "CandidatePanel+SettingsRing.swift", "CandidatePanel+Ground.swift", "CandidatePanel+Light.swift", "CandidatePanel+Beside.swift",
                          "CandidatePanel+Showing.swift", "CandidatePanel+Presence.swift", "CandidatePanel+Placement.swift", "CandidateChatLook.swift",
                          "CandidateView+Look.swift", "CandidateView+Layout.swift", "CandidateView+Measuring.swift", "CandidateView+Motion.swift", "CandidateView+Pointer.swift"]
            .map { folder.appendingPathComponent($0).path }
            .filter { FileManager.default.fileExists(atPath: $0) && !sources.contains($0) }
        return sources + companions
    }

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

    private static func atStart(for sources: [String], repository: URL) throws -> Initializers {
        var files = try initializer("no_saved_state", repository: repository, """
            import Foundation

            @_cdecl("allinoneime_tests_no_saved_state")
            public func allinoneimeTestsNoSavedState() {
                let defaults = UserDefaults.standard
                var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
                arguments["ApplePersistenceIgnoreState"] = true
                defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            }

            """)
        if sources.contains(where: { $0.hasSuffix("/Sources/AllInOneIME/SecureInput.swift") }) {
            let secureInput = try initializer("secure_input_off", repository: repository, """
                @_cdecl("allinoneime_tests_secure_input_off")
                public func allinoneimeTestsSecureInputOff() { SecureInput.probe = { nil } }

                """)
            files.swift += secureInput.swift
            files.objects += secureInput.objects
        }
        return files
    }

    private struct Initializers {
        var swift: [String]
        var objects: [String]
    }

    private static func initializer(_ name: String, repository: URL, _ swift: String) throws -> Initializers {
        try initializers.withLock { made in
            if let files = made?[name] { return files }
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("source-compiler-\(name)-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let source = folder.appendingPathComponent("\(name).swift")
            let initializer = folder.appendingPathComponent("\(name).c")
            let object = folder.appendingPathComponent("\(name).o")
            TestScratch.removeWithRun(folder)
            try swift.write(to: source, atomically: true, encoding: .utf8)
            try """
                void allinoneime_tests_\(name)(void);
                __attribute__((constructor)) static void start(void) { allinoneime_tests_\(name)(); }

                """.write(to: initializer, atomically: true, encoding: .utf8)
            let clang = try run(["clang", "-c", initializer.path, "-o", object.path], repository: repository,
                                timeout: 60)
            guard clang.status == 0 else {
                throw CompileError("compiling \(initializer.lastPathComponent):\n\(clang.output)")
            }
            let files = Initializers(swift: [source.path], objects: [object.path])
            made = (made ?? [:]).merging([name: files]) { $1 }
            return files
        }
    }
    private static let initializers = Remembered<[String: Initializers]>()

    private final class Remembered<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value?

        func withLock<T>(_ body: (inout Value?) throws -> T) rethrows -> T {
            lock.lock()
            defer { lock.unlock() }
            return try body(&value)
        }
    }

    private static func copyCoreResources(from products: URL, besides executable: URL) throws {
        let fm = FileManager.default
        let resources = products.appendingPathComponent("AllInOneIME-Core_AllInOneIMECore.bundle")
        let copy = executable.deletingLastPathComponent().appendingPathComponent(resources.lastPathComponent)
        guard fm.fileExists(atPath: resources.path), !fm.fileExists(atPath: copy.path) else { return }
        try fm.copyItem(at: resources, to: copy)
    }

    private static func productsDirectory(repository: URL) throws -> URL {
        let build = repository.appendingPathComponent(".build")
        let testBundle = Bundle.allBundles.first { $0.bundleURL.lastPathComponent == "AllInOneIMEMacTests.xctest" }
        let candidates = [testBundle?.bundleURL.deletingLastPathComponent(),
                          loadedTestBundle?.deletingLastPathComponent(),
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

    private static var loadedTestBundle: URL? {
        var image = Dl_info()
        guard dladdr(#dsohandle, &image) != 0, let file = image.dli_fname else { return nil }
        let bundle = URL(fileURLWithPath: String(cString: file)).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return bundle.pathExtension == "xctest" ? bundle : nil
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

    static func run(_ arguments: [String], repository: URL, timeout: TimeInterval,
                    waited: TimeInterval = 0) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-compiler-\(UUID().uuidString).log")
        TestScratch.removeWithRun(log)
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let driverTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-compiler-\(UUID().uuidString)", isDirectory: true)
        TestScratch.removeWithRun(driverTemp)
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

    private struct CompileError: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
