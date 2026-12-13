import Foundation
import Testing

/// config.json was read again and decoded on the main thread at the first key after it changed (`LiveConfig.currentIfValid`,
/// H17); a large file takes long to decode. A file up to `LiveConfig.parsedOnKeyBytes` is still parsed on the key; a
/// larger one that changed is read off the main thread (`LiveConfig.read`), the config as last read given meanwhile, and
/// taken (`LiveConfig.take`) once in. Read from the input method's sources (its executable target can't be linked into a
/// test).
struct AuditCLiveConfigTests {
    @Test func aLargeConfigIsReadOffTheMainThread() throws {
        let live = try AuditCSource.code("Sources/AllInOneIME/LiveSettings.swift")
        let config = try AuditCSource.block(live, "enum LiveConfig")
        #expect(config.contains("static let parsedOnKeyBytes"), "LiveConfig has no parsedOnKeyBytes")
        let current = try AuditCSource.block(config, "static var currentIfValid")
        #expect(current.contains("parsedOnKeyBytes"), "currentIfValid parses every file on the key:\n\(current)")

        // `read(` off the main thread: in currentIfValid, or in a function of LiveConfig it calls.
        var places = [current]
        let functions = try NSRegularExpression(pattern: #"static func (\w+)\("#)
        for match in functions.matches(in: config, range: NSRange(config.startIndex..., in: config)) {
            guard let range = Range(match.range(at: 1), in: config) else { continue }
            let name = String(config[range])
            guard name != "read", name != "take", current.contains("\(name)(") else { continue }
            places.append(try AuditCSource.block(config, "static func \(name)("))
        }
        let readOffMain = places.contains { code in
            AuditCSource.positions(of: "read(", in: code).contains { position in
                // `read(` itself, not `thread(` or `spread(`.
                let before = position > code.startIndex ? code[code.index(before: position)] : " "
                return !(before.isLetter || before.isNumber || before == "_") && AuditCSource.isOffMain(position, in: code)
            }
        }
        #expect(readOffMain, "a large config isn't read (LiveConfig.read) off the main thread:\n\(places.joined(separator: "\n"))")
        #expect(places.contains { $0.contains("take(") }, "what was read off the main thread isn't taken (LiveConfig.take)")
    }
}
