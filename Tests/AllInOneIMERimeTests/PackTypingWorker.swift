import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

enum PackTypingWorker {
    static let rootKey = "ALLINONEIME_PACK_TYPING_ROOT"
    static var root: URL? { ProcessInfo.processInfo.environment[rootKey].map { URL(fileURLWithPath: $0, isDirectory: true) } }
    static let looked = 10
    static let deployLimit: TimeInterval = 240
    static let limit: TimeInterval = 420

    static let pack = RimeFixture.sharedData
    static let manifestFile = pack.appendingPathComponent("pack.json")
    static let manifest = try? JSONDecoder().decode(LanguagePackManifest.self, from: Data(contentsOf: manifestFile))
    static var runs: Bool { root == nil && FileManager.default.fileExists(atPath: manifestFile.path) }
    static func isAtLeast(_ version: String?) -> Bool {
        guard let installed = manifest?.version, let version else { return true }
        return SemVer.compare(installed, version) >= 0
    }

    enum Step: Codable, Sendable {
        case deploy(scheme: String, shapeCode: String?)
        case type(String)
        case learn([String], keys: String)
        case remove([String])
        case replacePack
    }

    struct Typed: Codable, Sendable, CustomStringConvertible {
        let keys: String
        let candidates: [String]

        func offers(_ word: String) -> Bool { candidates.contains(word) }
        var description: String {
            "\(keys) → \(candidates.isEmpty ? "nothing" : candidates.joined(separator: " ")) (at most \(PackTypingWorker.looked) looked at)"
        }
    }

    struct Report: Codable, Sendable {
        var began = Date()
        var ended = Date()
        var typed: [Typed] = []
        var userFiles: [String] = []
        var luaErrors: [String] = []
        var failure: String?

        subscript(keys: String) -> Typed { typed.first { $0.keys == keys } ?? Typed(keys: keys, candidates: []) }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func run(_ steps: [Step]) throws -> Report {
        let fm = FileManager.default
        let root = TestScratch.temporary("pack-typing-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try JSONEncoder().encode(steps).write(to: stepsFile(root))
        let output = root.appendingPathComponent("output.txt")
        fm.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }

        let process = try childProcess(root, output: handle)
        try process.run()
        let deadline = Date().addingTimeInterval(limit)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        let late = process.isRunning
        if late { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()

        let said = lastLines(of: output) { $0.range(of: #"^(◇|↳|I\d{8} |WARNING: Logging before)"#, options: .regularExpression) == nil }
        guard !late else { throw Failure("the typing process still ran after \(Int(limit)) s:\n\(said)") }
        guard process.terminationReason == .exit else { throw Failure("signal \(process.terminationStatus) ended the typing process:\n\(said)") }
        guard process.terminationStatus == 0, let data = try? Data(contentsOf: reportFile(root)) else {
            throw Failure("the typing process ended with \(process.terminationStatus):\n\(said)")
        }
        var report = try JSONDecoder().decode(Report.self, from: data)
        if let failure = report.failure { throw Failure(failure) }
        report.luaErrors = LuaStandInRimeTests.luaErrors(in: root).filter { !$0.hasPrefix("W") }
        return report
    }

    static func stepsFile(_ root: URL) -> URL { root.appendingPathComponent("steps.json") }
    static func reportFile(_ root: URL) -> URL { root.appendingPathComponent("report.json") }

    private static func childProcess(_ root: URL, output: FileHandle) throws -> Process {
        let process = Process(), suite = "PackTypingWorkerTests"
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", suite, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", suite]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[rootKey] = root.path
        environment["ALLINONEIME_THIRDPARTY"] = RimeFixture.thirdParty.path
        process.environment = environment
        process.standardOutput = output
        process.standardError = output
        return process
    }

    static func lastLines(of file: URL, where wanted: (Substring) -> Bool) -> String {
        String(decoding: (try? Data(contentsOf: file)) ?? Data(), as: UTF8.self).split(separator: "\n").filter(wanted).suffix(8)
            .joined(separator: "\n")
    }
}

extension PackTypingWorker {
    final class Typist {
        let root: URL
        let store: LanguagePackStore
        let user: URL
        let scripts: URL
        var report = Report()
        private var session: RimeSession?
        private var removed: [String] = []

        var pack: URL { store.folder(.chinesePinyin) }
        var logs: URL { root.appendingPathComponent("logs", isDirectory: true) }

        init(_ root: URL) throws {
            let fm = FileManager.default
            self.root = root
            store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks", isDirectory: true))
            user = root.appendingPathComponent("Rime", isDirectory: true)
            scripts = root.appendingPathComponent("rime-lua", isDirectory: true)
            for folder in [store.directory, user, scripts] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
            for script in [RemovedCandidatesFilterRimeTests.script,
                           RimeFixture.thirdParty.appendingPathComponent("rime-aux-code/lua/\(ShapeCode.luaFilter).lua")] {
                try fm.copyItem(at: script, to: scripts.appendingPathComponent(script.lastPathComponent))
            }
            try fm.copyItem(at: PackTypingWorker.pack, to: pack)
        }

        func follow(_ step: Step) throws {
            switch step {
            case let .deploy(scheme, shapeCode):
                try deploy(try #require(PinyinScheme(rawValue: scheme)), shapeCode.flatMap(ShapeCode.init(rawValue:)))
            case let .type(keys):
                report.typed.append(Typed(keys: keys, candidates: try candidates(keys)))
            case let .learn(characters, keys):
                try learn(characters, keys: keys)
            case let .remove(words):
                removed = words
                session?.setRemovedCandidates(words)
            case .replacePack:
                try FileManager.default.removeItem(at: pack)
                try FileManager.default.copyItem(at: PackTypingWorker.pack, to: pack)
            }
        }

        func finish() throws {
            report.ended = Date()
            report.userFiles = (try? FileManager.default.subpathsOfDirectory(atPath: user.path)) ?? []
            try JSONEncoder().encode(report).write(to: PackTypingWorker.reportFile(root))
        }

        private func deploy(_ scheme: PinyinScheme, _ shapeCode: ShapeCode?) throws {
            let service = RimeService.shared, openCC = TraditionalChineseRimeTests.openCC
            session = nil
            try store.linkCode(.chinesePinyin, from: scripts, userDir: user)
            try RimeService.prepareUserFolder(sharedDataDir: pack, userDataDir: user, logDir: logs, openCCDir: openCC)
            let listed = try PinyinScheme.applySchemaList(scheme, userDir: user, sharedData: pack)
            _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: scheme, shapeCode: shapeCode,
                                      schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
            if service.isStarted {
                service.redeploy()
            } else {
                try service.start(sharedDataDir: pack, userDataDir: user, logDir: logs, fullCheck: true, openCCDir: openCC)
            }
            guard service.waitUntilReady(timeout: PackTypingWorker.deployLimit) else {
                throw Failure("\(scheme.schema): librime still deployed after \(Int(PackTypingWorker.deployLimit)) s")
            }
            guard service.deploymentStatus == .succeeded else { throw Failure("\(scheme.schema): librime didn't deploy it\n\(errors())") }
            guard let made = service.makeSession(), made.selectSchema(scheme.schema) else {
                throw Failure("\(scheme.schema) can't be typed in after the deployment (the schema list: \(listed))\n\(errors())")
            }
            made.setRemovedCandidates(removed)
            session = made
        }

        private func errors() -> String {
            PackTypingWorker.lastLines(of: root.appendingPathComponent("output.txt")) {
                $0.range(of: #"^E\d{8} "#, options: .regularExpression) != nil
            }
        }

        private func enter(_ keys: String) throws -> RimeSession {
            guard let session else { throw Failure("\(keys): nothing is deployed yet") }
            session.clearComposition()
            for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
            return session
        }

        private func candidates(_ keys: String) throws -> [String] {
            let session = try enter(keys)
            defer { session.clearComposition() }
            var texts: [String] = []
            while texts.count < PackTypingWorker.looked {
                let page = session.snapshot()
                texts += page.candidates.map(\.text)
                if page.isLastPage || page.candidates.isEmpty { break }
                _ = session.processKey(RimeKey.pageDown, mask: 0)
            }
            return Array(texts.prefix(PackTypingWorker.looked))
        }

        private func learn(_ characters: [String], keys: String) throws {
            let session = try enter(keys)
            for character in characters {
                guard pick(character, in: session) else { throw Failure("\(character) isn't among the candidates of \(keys)") }
            }
            let committed = session.takeCommit()
            guard committed == characters.joined() else {
                throw Failure("\(characters.joined()) was picked, \(committed ?? "nothing") was put in")
            }
        }

        private func pick(_ character: String, in session: RimeSession) -> Bool {
            for _ in 0..<100 {
                let page = session.snapshot()
                if let row = page.candidates.firstIndex(where: { $0.text == character }) { return session.selectCandidate(onPage: row) }
                if page.isLastPage || page.candidates.isEmpty { return false }
                _ = session.processKey(RimeKey.pageDown, mask: 0)
            }
            return false
        }
    }
}

@Suite(.enabled(if: PackTypingWorker.root != nil))
struct PackTypingWorkerTests {
    @Test func followsTheSteps() throws {
        let root = try #require(PackTypingWorker.root)
        let steps = try JSONDecoder().decode([PackTypingWorker.Step].self, from: Data(contentsOf: PackTypingWorker.stepsFile(root)))
        let typist = try PackTypingWorker.Typist(root)
        do {
            for step in steps {
                FileHandle.standardError.write(Data("now: \(step)\n".utf8))
                try typist.follow(step)
            }
        } catch let failure as PackTypingWorker.Failure {
            typist.report.failure = failure.description
        }
        try typist.finish()
    }
}
