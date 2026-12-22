import Darwin
import Foundation
import Testing

@Suite(.enabled(if: ExtensionSourceCommandLine.binary != nil, "needs the built app binary (swift build)"), .serialized)
struct SettingsImageMemoryTests {
    static let limit: UInt64 = 1_200_000_000

    static func footprint(_ pid: pid_t) -> UInt64 {
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return status == 0 ? usage.ri_phys_footprint : 0
    }

    @Test(.timeLimit(.minutes(3)))
    func drawingTheWeekPagesFreesEachPagesMemory() async throws {
        let pictures = try await Self.draw(["--week-stats-images"], until: nil)
        defer { try? FileManager.default.removeItem(at: pictures.deletingLastPathComponent()) }
        let drawn = try FileManager.default.contentsOfDirectory(atPath: pictures.path)
        #expect(Set(["week-settings.png", "week-settings-en.png", "week-settings-first-en-dark.png"]).isSubset(of: drawn), "\(drawn)")
    }

    @Test(.timeLimit(.minutes(3)), arguments: [["zh"], []])
    func theSettingsPicturesComeWithTheListOfSettings(language: [String]) async throws {
        let pictures = try await Self.draw(["--settings-image"], language: language, until: "settings-common.png")
        defer { try? FileManager.default.removeItem(at: pictures.deletingLastPathComponent()) }
        let data = try Data(contentsOf: pictures.appendingPathComponent("settings.json"))
        let rows = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let magicKey = try #require(rows.first { $0["id"] as? String == "magicKey" })
        #expect(magicKey["title"] as? String == (language.isEmpty ? "Magic key" : "魔法键"))
        #expect(magicKey["page"] as? String == "common")
        #expect(rows.allSatisfy { ($0["title"] as? String)?.isEmpty == false })
    }

    @Test(.timeLimit(.minutes(1)))
    func aListOfSettingsThatCannotBeWrittenFailsTheRun() async throws {
        let folder = TestScratch.temporary("app-images-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let taken = folder.appendingPathComponent("out/settings.json")
        try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: true)
        let process = try Self.start(["--settings-image", folder.appendingPathComponent("out").path], home: folder)
        while process.isRunning { try await Task.sleep(for: .milliseconds(100)) }
        #expect(process.terminationReason == .exit && process.terminationStatus == 1)
    }

    static func start(_ arguments: [String], home: URL) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(ExtensionSourceCommandLine.binary))
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment
            .merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path, "TMPDIR": home.path + "/"]) { $1 }
        (process.standardInput, process.standardOutput, process.standardError) =
            (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
        try process.run()
        return process
    }

    static func draw(_ option: [String], language: [String] = [], until last: String?) async throws -> URL {
        let folder = TestScratch.temporary("app-images-\(UUID().uuidString)", isDirectory: true)
        let (home, pictures) = (folder.appendingPathComponent("home"), folder.appendingPathComponent("out"))
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let process = try start(option + [pictures.path] + language, home: home)
        var (peak, stopped): (UInt64, Bool) = (0, false)
        while process.isRunning {
            peak = max(peak, footprint(process.processIdentifier))
            stopped = last.map { FileManager.default.fileExists(atPath: pictures.appendingPathComponent($0).path) } ?? false
            if stopped || peak > limit { kill(process.processIdentifier, SIGKILL) }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(peak > 0 && peak < limit, "\(peak / 1_000_000) MB")
        #expect(stopped || (process.terminationReason == .exit && process.terminationStatus == 0))
        return pictures
    }
}
