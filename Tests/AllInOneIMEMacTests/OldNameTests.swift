import Foundation
import Testing

struct OldNameTests {
    @Test func noFileOfTheRepositoryHasTheOldName() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let git = Process()
        git.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        git.arguments = ["-C", root.path, "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
        let output = Pipe()
        git.standardOutput = output
        git.standardError = FileHandle.nullDevice
        try git.run()
        let listed = output.fileHandleForReading.readDataToEndOfFile()
        git.waitUntilExit()
        try #require(git.terminationStatus == 0, "git ls-files failed in \(root.path)")
        let paths = listed.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
        try #require(paths.count > 100)

        let name = Data(("ai" + "pin" + "yin").utf8)
        var found: [String] = []
        for path in paths {
            if path.lowercased().contains(String(decoding: name, as: UTF8.self)) {
                found.append(path)
                continue
            }
            guard let data = FileManager.default.contents(atPath: root.appendingPathComponent(path).path) else { continue }
            let lowered = Data(data.map { (0x41...0x5A).contains($0) ? $0 | 0x20 : $0 })
            if lowered.range(of: name) != nil { found.append(path) }
        }
        #expect(found.isEmpty, "the old name is in \(found.count) file(s): \(found.joined(separator: ", "))")
    }
}
