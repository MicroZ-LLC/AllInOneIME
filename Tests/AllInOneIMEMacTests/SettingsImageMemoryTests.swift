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
        let folder = TestScratch.temporary("week-images-\(UUID().uuidString)", isDirectory: true)
        let home = folder.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(ExtensionSourceCommandLine.binary))
        process.arguments = ["--week-stats-images", folder.appendingPathComponent("out").path]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        (process.standardInput, process.standardOutput, process.standardError) =
            (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
        try process.run()
        var peak: UInt64 = 0
        while process.isRunning {
            peak = max(peak, Self.footprint(process.processIdentifier))
            if peak > Self.limit { kill(process.processIdentifier, SIGKILL) }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(peak > 0 && peak < Self.limit, "\(peak / 1_000_000) MB")
    }
}
