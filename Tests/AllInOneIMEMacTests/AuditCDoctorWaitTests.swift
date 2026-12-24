import Foundation
import Testing

struct AuditCDoctorWaitTests {
    @Test func theAssistantAwaitsTheInputSource() throws {
        let doctor = try AuditCSource.code("Sources/AllInOneIME/DoctorSession.swift")
        let sleeps = AuditCSource.positions(of: "Thread.sleep", in: doctor).map { AuditCSource.line(at: $0, in: doctor) }
        #expect(sleeps.isEmpty, "the main thread sleeps: \(sleeps)")
        for wait in ["waitForSource(", "waitUntilEnabled("] {
            let calls = AuditCSource.positions(of: wait, in: doctor).map { AuditCSource.line(at: $0, in: doctor) }
            #expect(!calls.isEmpty, "DoctorSession no longer calls \(wait)")
            let blocking = calls.filter { $0.range(of: #"\bawait\b"#, options: .regularExpression) == nil }
            #expect(blocking.isEmpty, "\(wait) called without await, waiting on the main thread: \(blocking)")
        }
    }

    @Test func theRegistrarWaitsWithoutBlocking() throws {
        let registrar = try AuditCSource.code("Sources/AllInOneIME/InputSourceRegistrar.swift")
        for name in ["waitForSource", "waitUntilEnabled"] {
            let bodies = try Self.asyncBodies(of: name, in: registrar)
            #expect(!bodies.isEmpty, "InputSourceRegistrar has no async \(name)")
            for body in bodies {
                #expect(body.contains("Task.sleep"), "async \(name) doesn't sleep with Task.sleep:\n\(body)")
                #expect(!body.contains("Thread.sleep"), "async \(name) blocks its thread:\n\(body)")
            }
        }
    }

    static func asyncBodies(of name: String, in code: String) throws -> [String] {
        try AuditCSource.positions(of: "func \(name)(", in: code).compactMap { (start: String.Index) throws -> String? in
            let open = try #require(code[start...].firstIndex(of: "{"), "\(name) has no body")
            let signature = String(code[start..<open])
            guard signature.range(of: #"\basync\b"#, options: .regularExpression) != nil else { return nil }
            return try AuditCSource.block(code, from: start)
        }
    }
}
