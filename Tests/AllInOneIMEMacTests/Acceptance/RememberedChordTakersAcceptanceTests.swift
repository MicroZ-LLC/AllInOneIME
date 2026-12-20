import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct RememberedChordTakersAcceptanceTests {
    typealias Switches = MagicChordSwitchesAcceptanceTests
    typealias Recheck = MagicChordRecheckAcceptanceTests
    typealias Live = MagicChordLiveCheckAcceptanceTests

    static let optionSpace = KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .option, name: "⌥Space")
    static let unknown = MagicChordTaker(kind: .unknownApp, name: "")

    final class FakeUnseenStore: UnseenChordStore, @unchecked Sendable {
        private let lock = NSLock()
        private var chord: KeyShortcut?
        init(_ chord: KeyShortcut?) { self.chord = chord }
        func load() -> KeyShortcut? { lock.withLock { chord } }
        func save(_ chord: KeyShortcut?) { lock.withLock { self.chord = chord } }
    }

    static func remembered(live: [MagicChordTaker], unseen: KeyShortcut?) -> RememberedChordTakers {
        RememberedChordTakers(live: Recheck.FakeTakers(found: live), unseen: FakeUnseenStore(unseen))
    }

    @Test func liveTakersAreReturnedAsTheyAre() {
        let live = [Recheck.raycast]
        #expect(Self.remembered(live: live, unseen: Self.optionSpace).takers(of: Self.optionSpace) == live)
        #expect(Self.remembered(live: live, unseen: nil).takers(of: Self.optionSpace) == live)
    }

    static let samePhysicalKey: [KeyShortcut] = [
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .option, name: "⌥Space"),
        KeyShortcut(keyCode: 0x0A, usage: 0x2C, modifiers: .option, name: "⌥ Space"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.option, .capsLock], name: "⌥Space"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.option, .leftOption], name: "⌥Space"),
    ]

    @Test(arguments: samePhysicalKey)
    func theSamePhysicalKeyKnownOnlyFromEvidenceIsRemembered(saved: KeyShortcut) {
        #expect(Self.remembered(live: [], unseen: saved).takers(of: Self.optionSpace) == [Self.unknown], "\(saved)")
    }

    static let otherKeys: [KeyShortcut] = [
        KeyShortcut(keyCode: 0x26, usage: 0x0D, modifiers: .option, name: "⌥J"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .command, name: "⌘Space"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.option, .shift], name: "⇧⌥Space"),
    ]

    @Test(arguments: otherKeys)
    func anotherKeyOrModifierIsNotRemembered(saved: KeyShortcut) {
        #expect(Self.remembered(live: [], unseen: saved).takers(of: Self.optionSpace).isEmpty, "\(saved)")
    }

    @Test func anEmptyStoreRemembersNothing() {
        #expect(Self.remembered(live: [], unseen: nil).takers(of: Self.optionSpace).isEmpty)
    }

    @Test func theRecheckReportsTheRememberedChordAsTaken() throws {
        let switches = MagicChordSwitches(writer: Switches.FakeHotkeyWriter(), store: Switches.FakeTurnedOffStore())
        let takers = Self.remembered(live: [], unseen: Self.optionSpace)
        let recheck = MagicChordRecheck(switches: switches, takers: takers)
        #expect(recheck.run(Recheck.config(Self.optionSpace)) == .taken([Self.unknown]))
        let forgotten = MagicChordRecheck(switches: switches, takers: Self.remembered(live: [], unseen: nil))
        #expect(forgotten.run(Recheck.config(Self.optionSpace)) == .free)
    }

    @Test func theStoreRoundTripsAndForgets() {
        let store = FakeUnseenStore(nil)
        store.save(Self.optionSpace)
        #expect(store.load() == Self.optionSpace)
        store.save(nil)
        #expect(store.load() == nil)
    }

    @Test func theStatusUsesTheRememberedTakersAndTheDialogSavesToTheStore() throws {
        let status = try MagicChordWiringAcceptanceTests.source("MagicChordStatus.swift")
        #expect(status.contains("RememberedChordTakers("))
        #expect(status.contains("UserDefaultsUnseenChordStore"))
        let dialog = try MagicChordWiringAcceptanceTests.source("MagicKeyDialog.swift")
        #expect(dialog.contains("UserDefaultsUnseenChordStore"))
    }

    static let commandBacktick = KeyShortcut(keyCode: 50, usage: 0x35, modifiers: .command, name: "⌘`")

    static var copiedMoveFocus: [SymbolicHotkey] {
        SymbolicHotkeys.fromCopied([
            ["kHISymbolicHotKeyCode": 50, "kHISymbolicHotKeyModifiers": 256, "kHISymbolicHotKeyEnabled": true],
        ])
    }

    @Test func commandBacktickIsMoveFocusToNextWindowWhenItIsOn() {
        let takers = Live.takers(copied: Self.copiedMoveFocus, preferences: [])
        let found = takers.takers(of: Self.commandBacktick)
        #expect(found == [MagicChordTaker(kind: .systemHotkey(ids: [27]), name: "Move focus to next window")], "\(found)")
    }

    @Test func useItAnywayOffersToTurnItOff() {
        let found = Live.takers(copied: Self.copiedMoveFocus, preferences: []).takers(of: Self.commandBacktick)
        #expect(MagicKeyFlow.useAnyway(found) == .confirmTurnOff(ids: [27], names: ["Move focus to next window"]))
    }

    @Test func itsDefaultParametersAreTheBacktickWithCommand() {
        #expect(SymbolicHotkeys.defaultParameters(id: 27) == [96, 50, 1_048_576])
    }
}
