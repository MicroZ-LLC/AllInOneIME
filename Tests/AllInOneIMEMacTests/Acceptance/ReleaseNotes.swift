import Foundation
import Testing

enum ReleaseNotes {
    static func pending(_ fragment: String, root: URL) -> String? {
        try? String(contentsOf: root.appendingPathComponent("changes/\(fragment)"), encoding: .utf8)
    }

    static func section(_ version: String, of changelog: String, root: URL) throws -> String {
        let log = try String(contentsOf: root.appendingPathComponent(changelog), encoding: .utf8)
        let heading = "^" + NSRegularExpression.escapedPattern(for: version) + #" ?[(（]\d{4}-\d{2}-\d{2}[)）]"#
        let section = log.components(separatedBy: "\n## ").dropFirst().first { $0.range(of: heading, options: .regularExpression) != nil }
        return try #require(section, "\(changelog) has no dated section \(version)")
    }

    static func text(fragment: String, version: String, changelog: String, root: URL) throws -> String {
        try pending(fragment, root: root) ?? section(version, of: changelog, root: root)
    }

    static func entries(_ text: String) -> [String] {
        text.components(separatedBy: "\n- ").dropFirst().map { $0.components(separatedBy: "\n#")[0] }
    }
}
