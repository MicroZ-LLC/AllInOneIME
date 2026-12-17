import Foundation
import Testing

/// Run the configured rule on small Swift files, with SwiftLint's Foundation regex options.
struct AuditEBlockingCallTests {
    private func findings(_ source: String) throws -> [String] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let config = try String(contentsOf: root.appendingPathComponent(".swiftlint.yml"), encoding: .utf8)
        let lines = config.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex(of: "  main_actor_blocking_call:"))
        let rule = lines.dropFirst(start + 1).prefix { $0.hasPrefix("    ") }
        let pattern = try #require(rule.first { $0.hasPrefix("    regex: '") })
        let capture = try #require(rule.first { $0.hasPrefix("    capture_group: ") })
        let group = try #require(Int(capture.dropFirst("    capture_group: ".count)))
        let regex = try NSRegularExpression(pattern: String(pattern.dropFirst("    regex: '".count).dropLast()),
                                            options: [.anchorsMatchLines, .dotMatchesLineSeparators])
        try #require(group <= regex.numberOfCaptureGroups)
        return regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            guard let range = Range($0.range(at: group), in: source) else { return nil }
            return String(source[range])
        }
    }

    @Test(arguments: [
        """
        @MainActor
        func load() {
            let data = try? Data(contentsOf: url)
            if let data {
                use(data)
            }
        }
        """,
        "@MainActor func load() { _ = try? Data(contentsOf: url) }",
        "Task { @MainActor in _ = try? Data(contentsOf: url) }",
        """
        Task { @MainActor in
            _ = try? Data(contentsOf: url)
        }
        """
    ])
    func mainActorReadsAreReportedAtTheCall(_ source: String) throws {
        let matches = try findings(source)
        #expect(matches.count == 1)
        #expect(matches.first?.hasPrefix("Data") == true)
    }

    @Test func aFollowingWorkerIsOutsideTheMainActorDeclaration() throws {
        let matches = try findings("""
        @MainActor
        func display() {
            show()
        }
        func worker() {
            _ = try? Data(contentsOf: url)
        }
        """)
        #expect(matches.isEmpty)
    }
}
