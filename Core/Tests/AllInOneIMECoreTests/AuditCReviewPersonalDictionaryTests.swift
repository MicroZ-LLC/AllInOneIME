import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The review of 0.7.8's freeze audit, part C: an import of a personal dictionary writes its table outside the store's
/// lock (`PersonalDictionaryStore.importDictionary`), so another import may commit meanwhile. Neither may undo or take in
/// the other: an import whose table write fails never removes what another import committed meanwhile, and the list
/// recovered from the tables (no manifest: `readState`) never takes in a table whose import hasn't committed. Each import
/// held (and failed) just before its table is written (`beforeWrite`); every path is the test's own
/// (AuditCPersonalDictionaryTests' setup and helpers).
@Suite(.serialized)
struct AuditCReviewPersonalDictionaryTests {
    let base: AuditCPersonalDictionaryTests
    var folder: URL { base.folder }

    init() throws {
        base = try AuditCPersonalDictionaryTests()
    }

    /// An import's write of its table held once armed, just before a table of the personal folder is written, until
    /// released (at most 20 s: a test never hangs on it), then failed (a full disk); `place`, where given, is written
    /// there first: the table as written, its import not committed yet.
    final class FailingTableGate: @unchecked Sendable {
        struct Failed: Error {}
        let reached = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        private let armed = Locked(initialState: true)
        let place: Data?

        init(place: Data? = nil) { self.place = place }

        func pass(_ url: URL) throws {
            guard url.lastPathComponent.hasSuffix(".dict.yaml"),
                  url.deletingLastPathComponent().lastPathComponent == "allinoneime_personal",
                  armed.withLock({ on in defer { on = false }; return on }) else { return }
            if let place { try place.write(to: url) }
            reached.signal()
            _ = release.wait(timeout: .now() + 20)
            throw Failed()
        }
    }

    func store(failing gate: FailingTableGate) -> PersonalDictionaryStore {
        var store = base.store()
        store.beforeWrite = { try gate.pass($0) }
        return store
    }

    /// The names the manifest lists ([] where there is none).
    func manifestNames() -> [String] {
        let url = folder.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dictionaries = manifest["dictionaries"] as? [[String: Any]] else { return [] }
        return dictionaries.compactMap { $0["name"] as? String }
    }

    /// The first import of all (no folder yet) held at its table, the folder made by then; a second import runs to the
    /// end meanwhile, its table and the manifest in that folder; then the first's table write fails. The second
    /// dictionary stays: listed, its table there, the wrapper importing it.
    @Test func aFailedFirstImportNeverRemovesAnImportCommittedMeanwhile() throws {
        #expect(!FileManager.default.fileExists(atPath: folder.path), "the personal folder is there before the first import")
        let gate = FailingTableGate()
        let failing = AuditCPersonalDictionaryTests.Import(store(failing: gate), from: try base.source("team_alpha", rows: 500))
        try #require(gate.reached.wait(timeout: .now() + 10) == .success, "the first import never got to its table")

        let committed = try base.store().importDictionary(from: try base.source("team_beta"), fuzzyPinyin: ["n-l"])
        try #require(try base.store().list() == [committed], "the second import isn't listed once done")

        gate.release.signal()
        try #require(failing.done.wait(timeout: .now() + 20) == .success, "the first import never finished")
        if case .success = failing.result { Issue.record("the first import's table write didn't fail") }

        let listed = try base.store().list()
        #expect(listed == [committed], "after the first import failed, the list is \(listed.map(\.name)): the second import's dictionary lost")
        let tables = (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { $0.hasSuffix(".dict.yaml") } ?? []
        #expect(tables.count == 1, "the personal folder's tables: \(tables) (the folder there: \(FileManager.default.fileExists(atPath: folder.path)))")
        base.expectConsistent(listed: 1)
    }

    /// A folder without a manifest (one lost; its list recovered from the tables). An import held once its table is
    /// written, its commit not made yet (the table placed there by the test as the import writes it); meanwhile the list
    /// is read and another import runs to the end. Neither takes the uncommitted table in: the list doesn't have it, nor
    /// does the manifest the other import commits. Then the held import fails (its table taken away): the wrapper imports
    /// only the tables there, and the list is the other import's dictionary alone.
    @Test func recoveryNeverListsATableWhoseImportHasntCommitted() throws {
        // The table team_beta's import writes, as another store of the test's own wrote it.
        let elsewhere = try AuditCPersonalDictionaryTests()
        _ = try elsewhere.store().importDictionary(from: try elsewhere.source("team_beta"), fuzzyPinyin: ["n-l"])
        let written = try #require(try FileManager.default.contentsOfDirectory(atPath: elsewhere.folder.path)
            .first { $0.hasPrefix("dict_") && $0.hasSuffix(".dict.yaml") }, "no table written elsewhere")
        let table = try Data(contentsOf: elsewhere.folder.appendingPathComponent(written))

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let gate = FailingTableGate(place: table)
        let held = AuditCPersonalDictionaryTests.Import(store(failing: gate), from: try base.source("team_beta"))
        try #require(gate.reached.wait(timeout: .now() + 10) == .success, "the import never got to its table")

        let meanwhile = try base.store().list()
        #expect(!meanwhile.contains { $0.name == "team_beta" }, "listed before its import committed: \(meanwhile.map(\.name))")
        let other = try base.store().importDictionary(from: try base.source("team_alpha"), fuzzyPinyin: ["n-l"])
        #expect(!manifestNames().contains("team_beta"), "the other import's manifest lists the import not committed: \(manifestNames())")

        gate.release.signal()
        try #require(held.done.wait(timeout: .now() + 20) == .success, "the held import never finished")
        if case .success = held.result { Issue.record("the held import's table write didn't fail") }
        #expect(try base.store().list() == [other])
        #expect(!manifestNames().contains("team_beta"), "the manifest lists the import that failed: \(manifestNames())")
        base.expectConsistent(listed: 1)
    }
}
