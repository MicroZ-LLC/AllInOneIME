import Foundation
import Testing

struct MagicKeyShowTests {
    @Test func everyChangeOfTheMagicKeyPlaysTheAnimation() throws {
        let executable = try MagicKeyOnlyOneChild.compile(Self.program, name: "magickey-show")
        let result = try ReviewUI076Process.run(executable, [], repository: MagicKeyOnlyOneChild.repository, timeout: 60)
        #expect(result.status == 0, "\(result.output)")
        let report = ReviewUI076Process.values(result.output)
        #expect(report["nothing changed"] == "false")
        for step in ["character to character", "character to combination", "combination to combination", "combination to character"] {
            #expect(report[step] == "true", "\(step): \(report[step] ?? "not told")")
        }
    }

    static var program: String {
        MagicKeyOnlyOneHarness.swift.replacingOccurrences(of: "MainActor.assumeIsolated { OnlyOneChild.run(arguments.first) }", with: "")
            .replacingOccurrences(of: "case \"places\": try places(home)", with: "").replacingOccurrences(of: "case \"keys\": try keys(home)", with: "") + swift
    }

    static let swift = #"""

@MainActor
enum ShowChild {
    static func plays(_ change: () -> Void) -> Bool {
        change()
        var played = false
        for _ in 0..<10 where !played {
            OnlyOneChild.pump(0.02)
            played = window.map { shows($0) } ?? false
        }
        OnlyOneChild.pump(0.2)
        return played
    }

    static var window: NSWindow?

    static func shows(_ window: NSWindow) -> Bool { window.contentView.map { contains($0) } ?? false }

    static func contains(_ view: NSView) -> Bool {
        view.subviews.contains { ($0 is MagicKeyBurstView && view is MagicKeyStageView && !$0.visibleRect.isEmpty) || contains($0) }
    }

    static func card(_ home: URL, _ character: String, _ chord: KeyShortcut?) throws -> SettingsModel {
        window?.close()
        let model = try OnlyOneChild.rig(home, character: character, chord: chord).model
        MagicChordStatus.shared.check = nil
        window = OnlyOneChild.host(Form { MagicKeyCard(model: model) }.formStyle(.grouped).magicKeyStage(), size: NSSize(width: 720, height: 150))
        return model
    }

    static func run() throws {
        let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? "/nonexistent")
        guard Config.defaultURL.standardizedFileURL.path.hasPrefix(home.standardizedFileURL.path) else { exit(3) }
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        MagicChordStatus.shared.frozen = true
        let same = try card(home, "~", nil)
        OnlyOneChild.emit("nothing changed", "\(plays { same.config.commandTrigger = "~" })")
        let character = try card(home, "~", nil)
        OnlyOneChild.emit("character to character", "\(plays { character.config.commandTrigger = "#" })")
        let combination = try card(home, "~", nil)
        OnlyOneChild.emit("character to combination", "\(plays { combination.config.magicChord = MagicChord.recommended })")
        let other = try card(home, "~", OnlyOneChild.optionF5)
        OnlyOneChild.emit("combination to combination", "\(plays { other.config.magicChord = MagicChord.recommended })")
        let back = try card(home, "~", MagicChord.recommended)
        OnlyOneChild.emit("combination to character", "\(plays { back.config.magicChord = nil })")
        fflush(stdout)
        _exit(0)
    }
}

MainActor.assumeIsolated {
    do { try ShowChild.run() } catch {
        print("FAIL \(error)")
        exit(4)
    }
}
"""#
}
