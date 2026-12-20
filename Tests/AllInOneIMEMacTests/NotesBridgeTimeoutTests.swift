import Foundation
import Testing

struct NotesBridgeTimeoutTests {
    static let source: String = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return (try? String(contentsOf: root.appendingPathComponent("Sources/AllInOneIME/NotesBridge.swift"), encoding: .utf8)) ?? ""
    }()

    static var scripts: [String] {
        source.components(separatedBy: "\"\"\"").enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
    }

    @Test func everyScriptWrapsItsNotesCallsInATimeout() throws {
        let scripts = try #require(Self.scripts.isEmpty ? nil : Self.scripts)
        #expect(scripts.count >= 3)
        for script in scripts {
            #expect(script.contains("with timeout of \\(appleEventTimeout) seconds"), "no timeout in: \(script.prefix(60))")
            #expect(script.contains("end timeout"))
            if let tell = script.range(of: "tell application \"Notes\""), let timeout = script.range(of: "with timeout of"),
               let endTimeout = script.range(of: "end timeout", options: .backwards) {
                #expect(timeout.lowerBound < tell.lowerBound && tell.upperBound < endTimeout.lowerBound)
            }
        }
    }

    @Test func theTimeoutIsAFewSeconds() throws {
        let match = try #require(Self.source.firstMatch(of: /static let appleEventTimeout = (\d+)/))
        let seconds = try #require(Int(match.output.1))
        #expect((1...120).contains(seconds))
    }
}
