import Foundation
import Testing
@testable import AllInOneIMECore

extension SettingsStoreTests {
    /// Taking the snapshot leaves the file alone. The worker sees the edits at quit, even if the window changes again.
    @Test func quitSavesTheSnapshotOnTheWorker() async throws {
        let url = try file(Self.handWritten)
        let store = SettingsStore(configURL: url)
        store.config.maxTokens = 1500
        let save = store.saveOnQuit()
        #expect(try text(url) == Self.handWritten)
        store.config.maxTokens = 700
        await Task.detached { save() }.value
        #expect(try text(url) == Self.handWritten.replacingOccurrences(of: "\"maxTokens\": 1000", with: "\"maxTokens\": 1500"))
        #expect(store.config.maxTokens == 700)
    }

    /// Sync replaced one hidden word and changed two other settings after the snapshot. The field's additions and
    /// removals apply to that new list, even if the field was the only thing edited in the window.
    @Test(arguments: [false, true])
    func quitMergesTheHiddenWordsFieldWithChangesOnDisk(alsoEditedSettings: Bool) async throws {
        let original = #"{"maxTokens":900,"redaction":{"customWords":["Blue","Green"]}}"#
        let url = try file(original)
        let store = SettingsStore(configURL: url)
        if alsoEditedSettings { store.config.maxTokens = 1500 }
        let save = store.saveOnQuit(words: (field: "Green, Yellow", shown: ["Blue", "Green"]))
        #expect(try text(url) == original)
        try writeElsewhere(#"{"typeOut":true,"maxTokens":900,"redaction":{"emails":false,"customWords":["Blue","Red"]}}"#, to: url)
        await Task.detached { save() }.value
        let saved = try Config.load(from: url)
        #expect(saved.maxTokens == (alsoEditedSettings ? 1500 : 900))
        #expect(saved.typeOut)
        #expect(!saved.redaction.emails)
        #expect(saved.redaction.customWords == ["Red", "Yellow"])
    }

    @Test(arguments: [false, true])
    func quitLeavesPreviewsAndUnreadableSettingsAlone(broken: Bool) async throws {
        let original = broken ? "{" : Self.handWritten
        let url = try file(original)
        let store = SettingsStore(configURL: url, persists: broken)
        #expect(store.canSave == !broken)
        store.config.maxTokens = 1500
        let save = store.saveOnQuit(words: (field: "Yellow", shown: []))
        await Task.detached { save() }.value
        #expect(try text(url) == original)
    }
}
