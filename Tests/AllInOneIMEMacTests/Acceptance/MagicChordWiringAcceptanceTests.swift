import Foundation
import Testing

struct MagicChordWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func braced(after marker: String, in source: String) -> Substring? {
        guard let start = source.range(of: marker), let open = source[start.upperBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = open
        while index < source.endIndex {
            if source[index] == "{" { depth += 1 }
            if source[index] == "}" {
                depth -= 1
                if depth == 0 { return source[open...index] }
            }
            index = source.index(after: index)
        }
        return nil
    }

    @Test func disableTurnsTheShortcutsBackOnBeforeDisablingTheSource() throws {
        let main = try Self.source("main.swift")
        let body = try #require(Self.braced(after: "func disable()", in: main))
        let restore = try #require(body.range(of: "MagicChordSwitches.system.restore(keeping: nil)"))
        let disable = try #require(body.range(of: "TISDisableInputSource"))
        #expect(restore.lowerBound < disable.lowerBound)
    }

    @Test func theDisableOptionCallsDisable() throws {
        let main = try Self.source("main.swift")
        let start = try #require(main.range(of: "case \"--disable\":"))
        let rest = main[start.upperBound...]
        let end = rest.range(of: "case \"")?.lowerBound ?? rest.endIndex
        #expect(rest[..<end].contains("disable()"))
    }

    @Test func theListenersDeinitReleasesEverythingItHolds() throws {
        let listener = try Self.source("MagicChordListener.swift")
        let body = try #require(Self.braced(after: "deinit", in: listener))
        #expect(body.contains("NSEvent.removeMonitor"))
        let tap = try #require(body.range(of: "CGEvent.tapEnable(tap:"))
        #expect(body[tap.upperBound...].contains("enable: false)"))
        #expect(body.contains("CFRunLoopRemoveSource"))
        #expect(body.contains("KeyGuard.shared.recordingChord = false"))
    }

    @Test func theCardRechecksWhenItAppears() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(Self.braced(after: ".onAppear", in: card))
        #expect(body.contains("recheck(model:"))
    }

    @Test func theInputMethodRechecksAtItsStart() throws {
        let main = try Self.source("main.swift")
        #expect(main.contains("MagicChordStatus.shared.recheck(config: LiveConfig.currentIfValid, atStart: true)"))
    }

    @Test func aConfigThatCouldNotBeLoadedIsRecheckedAsNil() throws {
        let status = try Self.source("MagicChordStatus.swift")
        let body = try #require(Self.braced(after: "func recheck(model:", in: status))
        #expect(body.contains("model.loadError == nil ? model.config : nil") || body.contains("model.loadError != nil ? nil : model.config"))
        #expect(body.contains("recheck(config:"))
    }
}
