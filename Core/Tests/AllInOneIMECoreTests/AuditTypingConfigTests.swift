import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Regression tests for typing, config patching, and KeySync read-migration fixes.
struct AuditTypingConfigTests {
    private final class RecordingEngine: PinyinEngine {
        let base = FakeEngine()
        var receivedKeycodes: [Int32] = []

        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            receivedKeycodes.append(keycode)
            return base.processKey(keycode, mask: mask)
        }
        func takeCommit() -> String? { base.takeCommit() }
        func snapshot() -> EngineSnapshot { base.snapshot() }
        func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
        func deleteCandidate(onPage index: Int) -> Bool { base.deleteCandidate(onPage: index) }
        func commitComposition() -> String? { base.commitComposition() }
        func clearComposition() { base.clearComposition() }
        func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
        var rawInput: String { base.rawInput }
    }

    @Test func textReplacementsDoesNotDecrementOutOfRangeDigitKey() {
        let rec = RecordingEngine()
        rec.base.dictionary["wo"] = ["我", "握"]
        let english = EnglishWordsEngine(base: rec, dictionary: EnglishDictionary([]))
        let engine = TextReplacementsEngine(base: english, read: { ["wo": "World"] })
        _ = engine.processKey(Int32(UInt8(ascii: "w")), mask: 0)
        _ = engine.processKey(Int32(UInt8(ascii: "o")), mask: 0)
        #expect(engine.snapshot().candidates.map { $0.text } == ["我", "World", "握"])

        // Digit '3' (after replacement at 1) maps to base's '2'.
        rec.receivedKeycodes.removeAll()
        _ = engine.processKey(0x33, mask: 0)
        #expect(rec.receivedKeycodes == [0x32])

        // Out-of-range digit '7' (0x37) passes through untouched rather than becoming '6' (0x36).
        engine.clearComposition()
        _ = engine.processKey(Int32(UInt8(ascii: "w")), mask: 0)
        _ = engine.processKey(Int32(UInt8(ascii: "o")), mask: 0)
        rec.receivedKeycodes.removeAll()
        _ = engine.processKey(0x37, mask: 0)
        #expect(rec.receivedKeycodes == [0x37])
    }

    @Test func jsonFileTextPatchedProducesValidJSONWhenReplacingSoleKey() throws {
        let input = #"{"autocomplete":true}"#
        let patched = JSONFileText.patched(input, setting: ["switchKey": .string("capsLock")],
                                           keys: ["autocomplete", "switchKey"])
        let result = try #require(patched)
        let parsed = try #require(try JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any])
        #expect(parsed["autocomplete"] == nil)
        #expect(parsed["switchKey"] as? String == "capsLock")
    }

    /// Pauses a keychain write once armed until released, so a concurrent Remove… can race with it.
    private final class WriteGate: @unchecked Sendable {
        let reached = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        private let armed = Locked(initialState: false)

        func arm() { armed.withLock { $0 = true } }

        func pass() {
            guard armed.withLock({ on in defer { on = false }; return on }) else { return }
            reached.signal()
            _ = release.wait(timeout: .now() + 20)
        }
    }

    private static func onThread(_ body: @escaping @Sendable () -> Void) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)
        Thread {
            body()
            done.signal()
        }.start()
        return done
    }

    @Test func keySyncRoutedReadDoesNotResurrectDeletedKeyOrUploadAfterTurnOff() {
        var login = APIKeys.Keychain.inMemory()
        login.kind = .legacy
        var synced = APIKeys.Keychain.inMemory()
        synced.kind = .synced
        var replaced = APIKeys.Keychain.inMemory()
        replaced.kind = .legacy

        _ = login.write("anthropic", "sk-test-EXAMPLE-0001", "AllInOneIME: Claude", "api.anthropic.com", "0001", nil)
        let originalRead = login.read
        let box = Locked<KeySync.Stores?>(initialState: nil)
        login.read = { account in
            let val = originalRead(account)
            if let s = box.withLock({ $0 }) { _ = s.store.delete(account) }
            return val
        }
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
        box.withLock { $0 = stores }

        _ = stores.store.read("anthropic")
        #expect(synced.read("anthropic") == nil)
        #expect(replaced.read("anthropic") == nil)

        // turnOff() called while login.read is waiting must not upload to synced or delete from login.
        var login2 = APIKeys.Keychain.inMemory()
        login2.kind = .legacy
        var synced2 = APIKeys.Keychain.inMemory()
        synced2.kind = .synced
        var replaced2 = APIKeys.Keychain.inMemory()
        replaced2.kind = .legacy
        _ = login2.write("openai", "sk-test-EXAMPLE-0002", "AllInOneIME: OpenAI", "api.openai.com", "0002", nil)
        let orig2 = login2.read
        let box2 = Locked<KeySync.Stores?>(initialState: nil)
        login2.read = { account in
            let val = orig2(account)
            box2.withLock { $0 }?.turnOff()
            return val
        }
        let stores2 = KeySync.Stores(login: login2, synced: synced2, replaced: replaced2, syncing: true)
        box2.withLock { $0 = stores2 }

        #expect(stores2.store.read("openai") == "sk-test-EXAMPLE-0002")
        #expect(synced2.read("openai") == nil)
        #expect(login2.read("openai") == "sk-test-EXAMPLE-0002")
    }

    private static func store(_ kind: APIKeys.Keychain.Kind) -> APIKeys.Keychain {
        var store = APIKeys.Keychain.inMemory()
        store.kind = kind
        return store
    }

    @Test func keySyncRoutedReadDeleteDuringSetAsideLeavesNoReplacedOrSyncedCopy() throws {
        let login = Self.store(.legacy), synced = Self.store(.synced), replacedBase = Self.store(.legacy)

        _ = login.write("anthropic", "sk-test-EXAMPLE-0003", "AllInOneIME: Claude", "api.anthropic.com", "0003", nil)
        let gate = WriteGate()
        var replaced = replacedBase
        replaced.write = { account, key, label, comment, ending, saved in
            gate.pass()
            return replacedBase.write(account, key, label, comment, ending, saved)
        }
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
        gate.arm()

        let readDone = Self.onThread { _ = stores.store.read("anthropic") }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)

        // Remove… while the lazy move is paused in setAside: must return without waiting and win over the move.
        let removeDone = Self.onThread { _ = stores.store.delete("anthropic") }
        #expect(removeDone.wait(timeout: .now() + 2) == .success)

        gate.release.signal()
        #expect(readDone.wait(timeout: .now() + 20) == .success)

        #expect(login.attributes("anthropic") == nil)
        #expect(replacedBase.attributes("anthropic") == nil)
        #expect(synced.attributes("anthropic") == nil)
    }

    @Test func keySyncRoutedReadDeleteDuringSyncedAddingDoesNotResurrectKey() throws {
        let login = Self.store(.legacy), syncedBase = Self.store(.synced), replaced = Self.store(.legacy)

        _ = login.write("openai", "sk-test-EXAMPLE-0004", "AllInOneIME: OpenAI", "api.openai.com", "0004", nil)
        let gate = WriteGate()
        var synced = syncedBase
        synced.add = { account, key, label, comment, ending, saved in
            gate.pass()
            return syncedBase.adding(account, key, label, comment, ending, saved)
        }
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
        gate.arm()

        let readDone = Self.onThread { _ = stores.store.read("openai") }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)

        // Remove… while the lazy move is paused in synced.adding: must return without waiting and leave all stores empty.
        let removeDone = Self.onThread { _ = stores.store.delete("openai") }
        #expect(removeDone.wait(timeout: .now() + 2) == .success)

        gate.release.signal()
        #expect(readDone.wait(timeout: .now() + 20) == .success)

        #expect(login.attributes("openai") == nil)
        #expect(replaced.attributes("openai") == nil)
        #expect(syncedBase.attributes("openai") == nil)
    }

    @Test func keySyncRoutedReadDeleteDuringSyncedAddingFollowedByTurnOffRemovesSyncedCopy() throws {
        let login = Self.store(.legacy), syncedBase = Self.store(.synced), replaced = Self.store(.legacy)

        _ = login.write("openai", "sk-test-EXAMPLE-0005", "AllInOneIME: OpenAI", "api.openai.com", "0005", nil)
        let gate = WriteGate()
        var synced = syncedBase
        synced.add = { account, key, label, comment, ending, saved in
            gate.pass()
            return syncedBase.adding(account, key, label, comment, ending, saved)
        }
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
        gate.arm()

        let readDone = Self.onThread { _ = stores.store.read("openai") }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)

        // Remove… completes while key sync is still on, then key sync is turned off before synced.adding resumes.
        let removeDone = Self.onThread { _ = stores.store.delete("openai") }
        #expect(removeDone.wait(timeout: .now() + 2) == .success)
        stores.turnOff()

        gate.release.signal()
        #expect(readDone.wait(timeout: .now() + 20) == .success)

        #expect(login.attributes("openai") == nil)
        #expect(replaced.attributes("openai") == nil)
        #expect(syncedBase.attributes("openai") == nil)
    }
}
