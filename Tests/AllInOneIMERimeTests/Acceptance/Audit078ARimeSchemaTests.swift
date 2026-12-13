import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

// Reproduction for the 0.7.8 audit's C4, written from the audit's text by the independent test author (AGENTS.md rules 11
// and 20). `RimeService.currentSchemaName()` and `RimeSession.schema` hand librime's `get_current_schema` a 256-byte buffer
// with its full count; librime copies the id with strncpy, which leaves no terminating NUL for an id of 256 bytes or more,
// and Swift's `String(cString:)` of a [CChar] without one traps ("input of String.init(cString:) must be
// null-terminated"). Expected: a schema id of any length doesn't crash (a long one may come back cut).
//
// How librime comes to tell such an id: a session's schema is the first of the schema list (`default.yaml`'s, as the
// user folder's `default.custom.yaml` patches it: the app copies its own there only where there is none, and leaves one
// the user edited as it is). librime doesn't check a schema id, and makes the session's Schema of it whether or not it
// has a schema file: it looks for `<id>.schema.yaml` in the user folder and its `build` folder, and one that isn't there
// (no such file, or no such folder) is only "missing schema file" as it deploys; the session has the id all the same.
// But a path component over 255 bytes (macOS's NAME_MAX) is an error, "File name too long": the deploy fails and no
// session is made. So an id of 256 bytes or more reaches a session only in parts joined with '/', no part of
// `<id>.schema.yaml` over 255 bytes, as the ids here are (an id in a user's schema list can be anything).
//
// librime starts once per process: the scenario runs in a process of its own (`RimeWorker`), with a user folder of its
// own. A trap there ends that process, and the test fails with its output (the trap's message in it).

struct Audit078ARimeSchemaTests {
    let root = TestScratch.temporary("rime-long-schema-id-\(UUID().uuidString)")

    static var runs: Bool { RimeWorker.scenario == nil && (RimeWorker.dataAvailable || RimeWorker.required) }

    /// The ids tried, by length: 256 bytes (the first that strncpy leaves without a NUL in the 256-byte buffer) and 600,
    /// in parts of under 200 bytes joined with '/' ("long_schema_256/xxx…/xxx…"), so that no part of `<id>.schema.yaml`
    /// is over NAME_MAX.
    static func longID(_ bytes: Int) -> String {
        var id = "long_schema_\(bytes)"
        while bytes - id.utf8.count > 200 { id += "/" + String(repeating: "x", count: 100) }
        return id + "/" + String(repeating: "x", count: bytes - id.utf8.count - 1)
    }

    /// A schema id of 256 bytes, first in the user's schema list: the session librime gives the app has it, and asking
    /// which schema it types with (`RimeSession.schema`, `RimeService.currentSchemaName()`) doesn't crash; the answer is
    /// the id or the part of it that fits. (Fails today: the worker process dies of "input of String.init(cString:) must
    /// be null-terminated".)
    @Test(.enabled(if: runs, "needs rime-ice (make deps)"))
    func aSchemaIdOf256BytesDoesntCrash() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("audit078a-long-schema-id-256", root: root)
    }

    /// The same with an id of 600 bytes: any length, not only one a buffer a little bigger would hold. (Fails today as
    /// above.)
    @Test(.enabled(if: runs, "needs rime-ice (make deps)"))
    func aSchemaIdOf600BytesDoesntCrash() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("audit078a-long-schema-id-600", root: root)
    }

    /// The scenario: librime started on a user folder whose schema list has `id` first (then rime-ice's), a session made.
    static func scenario(_ id: String, root: URL) throws {
        let user = root.appendingPathComponent("Rime")
        let logs = root.appendingPathComponent("logs")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        // The user's own patch, as one edited in the user folder (`prepareUserFolder` leaves it as it is).
        let patch = "patch:\n  schema_list:\n    - schema: \(id)\n    - schema: rime_ice\n"
        try Data(patch.utf8).write(to: user.appendingPathComponent("default.custom.yaml"))
        let service = RimeService.shared
        try service.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: logs, fullCheck: true)
        try #require(service.waitUntilReady(timeout: 180), "librime didn't finish deploying")
        let session = try #require(service.makeSession(), "librime made no session for the schema list\n\(librimeLog(logs))")

        // The premise: librime tells the session's schema as that id (asked with a buffer that holds it and its NUL).
        var buffer = [CChar](repeating: 0, count: 4096)
        try #require(session.api.pointee.get_current_schema(session.id, &buffer, buffer.count) != 0,
                     "librime tells no schema for the session\n\(librimeLog(logs))")
        let told = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        try #require(told == id, "librime tells \(told.utf8.count) bytes: \(told)\n\(librimeLog(logs))")

        // What the app asks (traps today).
        let schema = session.schema
        #expect(schema.map { !$0.isEmpty && id.hasPrefix($0) } ?? true, "the session's schema: \(schema ?? "nil")")
        let name = service.currentSchemaName()
        #expect(name.map { !$0.isEmpty && id.hasPrefix($0) } ?? true, "the schema for new sessions: \(name ?? "nil")")
        print("schema told: \(schema?.utf8.count ?? -1) bytes, current schema name: \(name?.utf8.count ?? -1) bytes")
    }

    /// librime's log lines about schemas (what it said of the long id as it deployed), for a premise that fails.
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
