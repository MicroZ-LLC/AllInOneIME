import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// F8: importing a personal dictionary writes its table (as large as the source, up to 32 MiB) while every other use of
/// the store waits for the import (`PersonalDictionaryStore`'s lock). Among those, fuzzy pinyin's patch
/// (`FuzzyPinyin.apply`), which the Mac makes on the main thread as a text field is focused, and `list()`: neither may
/// wait for a table being written. Once the import is done, its dictionary is listed and its table is there: a fuzzy
/// pinyin change meanwhile never takes the table for one nobody lists, and removes it. The import is held just before
/// its table is written (`beforeWrite`, called for the table whichever way it is written); every path is the test's own.
@Suite(.serialized)
struct AuditCPersonalDictionaryTests {
    let root = TestScratch.temporary("auditc-personal-dictionary-\(UUID().uuidString)")
    var user: URL { root.appendingPathComponent("Rime") }
    var schema: URL { root.appendingPathComponent("rime_ice.schema.yaml") }
    var folder: URL { user.appendingPathComponent("allinoneime_personal") }

    init() throws {
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try "schema:\n  schema_id: rime_ice\nspeller:\n  algebra:\n    - derive/^([nl])ue$/$1ve/\ntranslator:\n  dictionary: rime_ice\n"
            .write(to: schema, atomically: true, encoding: .utf8)
        try "---\nname: rime_ice\nversion: \"1\"\nsort: by_weight\n...\n你好\tni hao\t1000\n"
            .write(to: root.appendingPathComponent("rime_ice.dict.yaml"), atomically: true, encoding: .utf8)
    }

    /// The import's writes held, once armed, just before a table of the personal folder is written, until released (at
    /// most 20 s: a test never hangs on it).
    final class TableGate: @unchecked Sendable {
        let reached = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        private let armed = Locked(initialState: true)

        func pass(_ url: URL) {
            guard url.lastPathComponent.hasSuffix(".dict.yaml"),
                  url.deletingLastPathComponent().lastPathComponent == "allinoneime_personal",
                  armed.withLock({ on in defer { on = false }; return on }) else { return }
            reached.signal()
            _ = release.wait(timeout: .now() + 20)
        }
    }

    func store(_ gate: TableGate? = nil) -> PersonalDictionaryStore {
        var store = PersonalDictionaryStore(userDirectory: user, schema: schema)
        if let gate { store.beforeWrite = { gate.pass($0) } }
        return store
    }

    /// A source dictionary named `name`, of `rows` entries (each its own word, so none is a duplicate).
    func source(_ name: String, rows: Int = 1) throws -> URL {
        let file = root.appendingPathComponent(name + ".dict.yaml")
        let entries = (0..<rows).map { "词\($0)\tci \(String(repeating: "a", count: $0 % 7 + 1))\t\($0 % 1000)" }
        try ("---\nname: \(name)\nversion: \"1\"\n...\n" + entries.joined(separator: "\n") + "\n")
            .write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// `body` on a thread of its own: signalled once it returned.
    static func onThread(_ body: @escaping @Sendable () -> Void) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)
        Thread {
            body()
            done.signal()
        }.start()
        return done
    }

    /// The tables in the folder, and those the wrapper imports: the same, so Rime can build it.
    func expectConsistent(listed: Int, sourceLocation: SourceLocation = #_sourceLocation) {
        let tables = Set(((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasSuffix(".dict.yaml") }.map { "allinoneime_personal/" + $0.dropLast(".dict.yaml".count) })
        #expect(tables.count == listed, "tables: \(tables)", sourceLocation: sourceLocation)
        let wrapper = (try? String(contentsOf: user.appendingPathComponent("allinoneime_personal.dict.yaml"), encoding: .utf8)) ?? ""
        let imported = Set(wrapper.split(separator: "\n").compactMap { line -> String? in
            line.hasPrefix("  - allinoneime_personal/") ? String(line.dropFirst(4)) : nil
        })
        #expect(imported == tables, "the wrapper imports \(imported), the folder has \(tables)", sourceLocation: sourceLocation)
    }

    /// An import held just before its table is written, on a thread of its own; what it returned or threw, once done.
    final class Import: @unchecked Sendable {
        let done: DispatchSemaphore
        private let outcome: Locked<Result<PersonalDictionary, Error>?>
        var result: Result<PersonalDictionary, Error>? { outcome.withLock { $0 } }

        init(_ store: PersonalDictionaryStore, from source: URL) {
            let outcome = Locked<Result<PersonalDictionary, Error>?>(initialState: nil)
            self.outcome = outcome
            done = AuditCPersonalDictionaryTests.onThread {
                let result = Result { try store.importDictionary(from: source, fuzzyPinyin: ["n-l"]) }
                outcome.withLock { $0 = result }
            }
        }
    }

    /// While an import writes its table, `list()` on another thread comes back at once (within 0.5 s), as does fuzzy
    /// pinyin's patch the way the Mac makes it as a field is focused (`FuzzyPinyin.apply`). Today both wait for the
    /// import's lock until the table is written. Once it is, both dictionaries are listed and their tables are there.
    @Test func listAndFuzzyPinyinDontWaitForATableBeingWritten() throws {
        let first = try store().importDictionary(from: try source("team_alpha"), fuzzyPinyin: ["n-l"])
        let gate = TableGate()
        let importing = Import(store(gate), from: try source("team_beta", rows: 2000))
        try #require(gate.reached.wait(timeout: .now() + 10) == .success, "the import never got to its table")

        let listed = Locked<[PersonalDictionary]?>(initialState: nil)
        let store = self.store(), user = self.user, schema = self.schema
        let listing = Self.onThread { listed.withLock { $0 = try? store.list() } }
        let listCameBack = listing.wait(timeout: .now() + 0.5) == .success
        let applying = Self.onThread { _ = try? FuzzyPinyin.apply(["n-l"], schema: schema, userDir: user) }
        let applyCameBack = applying.wait(timeout: .now() + 0.5) == .success

        gate.release.signal()
        #expect(listCameBack, "list() waited for the import writing its table")
        #expect(applyCameBack, "FuzzyPinyin.apply waited for the import writing its table")
        // The table not written yet: the list as it was.
        if listCameBack { #expect(listed.withLock { $0 } == [first]) }

        try #require(importing.done.wait(timeout: .now() + 20) == .success, "the import never finished")
        #expect(listCameBack || listing.wait(timeout: .now() + 10) == .success)
        #expect(applyCameBack || applying.wait(timeout: .now() + 10) == .success)
        let second = try #require(try importing.result?.get())
        #expect(second.name == "team_beta" && second.entryCount == 2000)
        #expect(try self.store().list() == [first, second])
        expectConsistent(listed: 2)
    }

    /// Fuzzy pinyin's patch made over and over, from another thread, all through an import (from just before its table
    /// is written to the import's end): never one of them takes the new table, written but not yet listed, for one
    /// nobody lists, and removes it. The import's dictionary is listed, its table there, the wrapper importing it.
    @Test func fuzzyPinyinMeanwhileNeverRemovesTheTableBeingImported() throws {
        let first = try store().importDictionary(from: try source("team_alpha"), fuzzyPinyin: ["n-l"])
        let gate = TableGate()
        let importing = Import(store(gate), from: try source("team_beta", rows: 20_000))
        try #require(gate.reached.wait(timeout: .now() + 10) == .success, "the import never got to its table")

        let stop = Locked(initialState: false), made = Locked(initialState: 0)
        let user = self.user, schema = self.schema
        let applying = Self.onThread {
            repeat {
                _ = try? FuzzyPinyin.apply(["n-l"], schema: schema, userDir: user)
                made.withLock { $0 += 1 }
            } while !stop.withLock { $0 }
        }
        gate.release.signal()
        try #require(importing.done.wait(timeout: .now() + 20) == .success, "the import never finished")
        stop.withLock { $0 = true }
        #expect(applying.wait(timeout: .now() + 10) == .success)

        let second = try #require(try importing.result?.get())
        #expect(made.withLock { $0 } > 0)
        #expect(try store().list() == [first, second])
        expectConsistent(listed: 2)
        // One more after it, as Rime's start makes: still both.
        _ = try FuzzyPinyin.apply(["n-l"], schema: schema, userDir: user)
        #expect(try store().list() == [first, second])
        expectConsistent(listed: 2)
    }

    /// The first import of all (no folder, no manifest yet) held before its table: `list()` comes back at once, with
    /// none; once done, the dictionary is listed.
    @Test func listDoesntWaitForTheFirstImport() throws {
        let gate = TableGate()
        let importing = Import(store(gate), from: try source("team_alpha", rows: 500))
        try #require(gate.reached.wait(timeout: .now() + 10) == .success, "the import never got to its table")
        let listed = Locked<[PersonalDictionary]?>(initialState: nil)
        let store = self.store()
        let listing = Self.onThread { listed.withLock { $0 = try? store.list() } }
        let cameBack = listing.wait(timeout: .now() + 0.5) == .success
        gate.release.signal()
        #expect(cameBack, "list() waited for the first import writing its table")
        if cameBack { #expect(listed.withLock { $0 } == []) }
        try #require(importing.done.wait(timeout: .now() + 20) == .success, "the import never finished")
        #expect(cameBack || listing.wait(timeout: .now() + 10) == .success)
        let first = try #require(try importing.result?.get())
        #expect(try store.list() == [first])
        expectConsistent(listed: 1)
    }
}
