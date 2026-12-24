import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicChordLiveCheckAcceptanceTests {
    static let optionSpace = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")
    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")
    static let controlSpace = KeyShortcut(keyCode: 0x31, modifiers: .control, name: "⌃Space")
    static let optionJ = KeyShortcut(keyCode: 0x26, modifiers: .option, name: "⌥J")

    static func takers(copied: [SymbolicHotkey] = [], preferences: [SymbolicHotkey] = [],
                       launchers: [LauncherHotkey] = []) -> MacChordTakers {
        MacChordTakers(systemHotkeys: { (copied: copied, preferences: preferences) }, launchers: { launchers },
                       language: { "en" })
    }

    static func hotkey(_ id: Int?, _ keyCode: UInt16, _ modifiers: Modifiers, enabled: Bool = true) -> SymbolicHotkey {
        SymbolicHotkey(id: id, keyCode: keyCode, modifiers: modifiers, enabled: enabled)
    }

    @Test func copiedHotkeysParse() {
        let entries: [[String: Any]] = [
            ["kHISymbolicHotKeyCode": 49, "kHISymbolicHotKeyModifiers": 256, "kHISymbolicHotKeyEnabled": true],
            ["kHISymbolicHotKeyCode": 49, "kHISymbolicHotKeyModifiers": 4096, "kHISymbolicHotKeyEnabled": false],
            ["kHISymbolicHotKeyCode": 126, "kHISymbolicHotKeyModifiers": 135168, "kHISymbolicHotKeyEnabled": true],
        ]
        let parsed = SymbolicHotkeys.fromCopied(entries)
        #expect(parsed == [Self.hotkey(nil, 49, .command), Self.hotkey(nil, 49, .control, enabled: false),
                           Self.hotkey(nil, 126, .control)], "\(parsed)")
    }

    @Test func preferencesParse() {
        let plist: [String: Any] = [
            "64": ["enabled": true, "value": ["parameters": [32, 49, 1_048_576], "type": "standard"]],
            "60": ["enabled": false, "value": ["parameters": [32, 49, 262_144], "type": "standard"]],
            "79": ["enabled": true],
        ]
        let parsed = SymbolicHotkeys.fromPreferences(plist)
        #expect(parsed.first { $0.id == 64 } == Self.hotkey(64, 49, .command), "\(parsed)")
        #expect(parsed.first { $0.id == 60 } == Self.hotkey(60, 49, .control, enabled: false), "\(parsed)")
        #expect(SymbolicHotkeys.parameters(id: 64, preferences: plist) == [32, 49, 1_048_576])
        #expect(SymbolicHotkeys.parameters(id: 79, preferences: plist) == nil)
    }

    @Test func spotlightTakesCommandSpace() {
        let takers = Self.takers(copied: [Self.hotkey(nil, 49, .command)], preferences: [Self.hotkey(64, 49, .command)])
        #expect(takers.takers(of: Self.commandSpace) == [MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")])
    }

    @Test func aDefaultHotkeyNotInThePlistIsNamed() {
        let takers = Self.takers(copied: [Self.hotkey(nil, 49, .control)])
        #expect(takers.takers(of: Self.controlSpace)
                == [MagicChordTaker(kind: .systemHotkey(ids: [60]), name: "Select the previous input source")])
    }

    @Test func twoHotkeysOnOneCombinationAreBothNamed() {
        let takers = Self.takers(copied: [Self.hotkey(nil, 49, .command)],
                                 preferences: [Self.hotkey(64, 49, .command), Self.hotkey(60, 49, .command)])
        #expect(takers.takers(of: Self.commandSpace)
                == [MagicChordTaker(kind: .systemHotkey(ids: [60, 64]), name: "Select the previous input source and Spotlight")])
    }

    @Test func aDisabledHotkeyTakesNothing() {
        let takers = Self.takers(copied: [Self.hotkey(nil, 49, .control, enabled: false)])
        #expect(takers.takers(of: Self.controlSpace).isEmpty)
    }

    @Test func takenButUnknownIsMacOS() {
        let takers = Self.takers(copied: [Self.hotkey(nil, 0x26, .option)])
        #expect(takers.takers(of: Self.optionJ) == [MagicChordTaker(kind: .system, name: "")])
    }

    @Test func raycastsHotkeyParses() throws {
        let option = try #require(LauncherHotkeys.raycast("Option-49"))
        #expect(option.keyCode == 49 && option.modifiers == .option)
        let command = try #require(LauncherHotkeys.raycast("Command-49"))
        #expect(command.keyCode == 49 && command.modifiers == .command)
        let both = try #require(LauncherHotkeys.raycast("Control-Option-49"))
        #expect(both.keyCode == 49 && both.modifiers == [.control, .option])
        #expect(LauncherHotkeys.raycast("garbage") == nil)
        #expect(LauncherHotkeys.raycast(nil) == nil)
        #expect(LauncherHotkeys.raycast("Hyper-49") == nil)
    }

    @Test func raycastTakesOptionSpace() {
        let raycast = LauncherHotkey(bundleID: "com.raycast.macos", name: "Raycast", keyCode: 49, modifiers: .option)
        let takers = Self.takers(launchers: [raycast])
        #expect(takers.takers(of: Self.optionSpace) == [MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")])
        #expect(takers.takers(of: Self.controlSpace).isEmpty)
    }

    @Test func onlyARunningLauncherOnTheExactCombinationUsesIt() {
        let original = LauncherHotkeys.running.withLock { $0 }
        defer { LauncherHotkeys.running.withLock { $0 = original } }
        let raycast = LauncherHotkey(bundleID: LauncherHotkeys.raycastID, name: "Raycast", keyCode: 49, modifiers: .option)
        LauncherHotkeys.running.withLock { $0 = { [raycast] } }
        let option = CGEventFlags.maskAlternate, command = CGEventFlags.maskCommand
        #expect(LauncherHotkeys.runningUses(keyCode: 49, flags: option.rawValue))
        #expect(!LauncherHotkeys.runningUses(keyCode: 38, flags: option.rawValue))
        #expect(!LauncherHotkeys.runningUses(keyCode: 49, flags: command.rawValue))
        #expect(!LauncherHotkeys.runningUses(keyCode: 49, flags: option.union(.maskShift).rawValue))
        LauncherHotkeys.running.withLock { $0 = { [] } }
        #expect(!LauncherHotkeys.runningUses(keyCode: 49, flags: option.rawValue))
    }

    @Test func alfredsHotkeyParses() throws {
        let option = try #require(LauncherHotkeys.alfred(["key": 49, "mod": 524_288]))
        #expect(option.keyCode == 49 && option.modifiers == .option)
        #expect(LauncherHotkeys.alfred(["key": 49]) == nil)
        #expect(LauncherHotkeys.alfred([:]) == nil)
        #expect(LauncherHotkeys.alfred(nil) == nil)
    }

    @Test func systemHotkeyNamesInChinese() {
        #expect(SymbolicHotkeys.name(id: 64, language: "zh-Hans") == "聚焦")
        #expect(SymbolicHotkeys.name(id: 60, language: "zh-Hans") == "选择上一个输入法")
        #expect(SymbolicHotkeys.name(id: 64, language: "en") == "Spotlight")
        #expect(SymbolicHotkeys.name(id: 60, language: "en") == "Select the previous input source")
    }
}
