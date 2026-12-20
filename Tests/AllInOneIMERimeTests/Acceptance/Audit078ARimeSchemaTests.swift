import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

struct Audit078ARimeSchemaTests {
    let root = TestScratch.temporary("rime-long-schema-id-\(UUID().uuidString)")

    static var runs: Bool { RimeWorker.scenario == nil && (RimeWorker.dataAvailable || RimeWorker.required) }

    static func longID(_ bytes: Int) -> String {
        var id = "long_schema_\(bytes)"
        while bytes - id.utf8.count > 200 { id += "/" + String(repeating: "x", count: 100) }
        return id + "/" + String(repeating: "x", count: bytes - id.utf8.count - 1)
    }

    @Test(.enabled(if: runs, "needs rime-ice (make deps)"))
    func aSchemaIdOf256BytesDoesntCrash() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("audit078a-long-schema-id-256", root: root)
    }

    @Test(.enabled(if: runs, "needs rime-ice (make deps)"))
    func aSchemaIdOf600BytesDoesntCrash() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("audit078a-long-schema-id-600", root: root)
    }

    static func scenario(_ id: String, root: URL) throws {
        let user = root.appendingPathComponent("Rime")
        let logs = root.appendingPathComponent("logs")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let patch = "patch:\n  schema_list:\n    - schema: \(id)\n    - schema: rime_ice\n"
        try Data(patch.utf8).write(to: user.appendingPathComponent("default.custom.yaml"))
        let service = RimeService.shared
        try service.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: logs, fullCheck: true)
        try #require(service.waitUntilReady(timeout: 180), "librime didn't finish deploying")
        let session = try #require(service.makeSession(), "librime made no session for the schema list\n\(librimeLog(logs))")

        var buffer = [CChar](repeating: 0, count: 4096)
        try #require(session.api.pointee.get_current_schema(session.id, &buffer, buffer.count) != 0,
                     "librime tells no schema for the session\n\(librimeLog(logs))")
        let told = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        try #require(told == id, "librime tells \(told.utf8.count) bytes: \(told)\n\(librimeLog(logs))")

        let schema = session.schema
        #expect(schema.map { !$0.isEmpty && id.hasPrefix($0) } ?? true, "the session's schema: \(schema ?? "nil")")
        let name = service.currentSchemaName()
        #expect(name.map { !$0.isEmpty && id.hasPrefix($0) } ?? true, "the schema for new sessions: \(name ?? "nil")")
        print("schema told: \(schema?.utf8.count ?? -1) bytes, current schema name: \(name?.utf8.count ?? -1) bytes")
    }

    static func librimeLog(_ logs: URL) -> String {
        let files = (try? FileManager.default.contentsOfDirectory(at: logs, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
            .split(separator: "\n").filter { $0.contains("schema") }.suffix(20).joined(separator: "\n")
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "audit078a-long-schema-id-256": { root in try scenario(longID(256), root: root) },
        "audit078a-long-schema-id-600": { root in try scenario(longID(600), root: root) },
    ]
}
