import Foundation
import Testing
@testable import AllInOneIMECore

/// A save or Remove… on this Mac while keys move (`KeySync.ChangedHere`, `Stores.turn`), beyond the acceptance tests'
/// copy-back: a change since the move was asked for, one while the move writes the account (never waited for, made
/// again after), one still being made across two moves, the move into iCloud Keychain, key sync turned off meanwhile,
/// and a Remove… that fails. The move is paused inside a read of `from`'s key or a write, as a slow keychain or a
/// password prompt would; all in memory.
@Suite(.serialized)
struct KeySyncChangedHereTests {
    static let key = "sk-test-EXAMPLE", newer = "sk-test-newer-EXAMPLE"

    /// Wraps a store whose next read, once armed, answers as of when it was asked, then waits for `turn`'s `during`.
    final class SlowRead: @unchecked Sendable {
        let reached = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        private let armed = Locked(initialState: false)

        func wrap(_ items: APIKeys.Keychain) -> APIKeys.Keychain {
            var store = items
            store.read = { [self] account in
                let key = items.read(account)
                if armed.withLock({ on in defer { on = false }; return on }) {
                    reached.signal()
                    _ = release.wait(timeout: .now() + 20)
                }
                return key
            }
            return store
        }

        /// `stores` turned `syncing` on a thread of its own, `during` run while the move waits in its first read; nil
        /// when it threw or never got to the pause.
        func turn(_ stores: KeySync.Stores, syncing: Bool, during: () -> Void) -> KeySync.Moves? {
            armed.withLock { $0 = true }
            let moves = Locked<KeySync.Moves?>(initialState: nil), done = DispatchSemaphore(value: 0)
            Thread {
                let made = try? stores.turn(syncing: syncing)
                moves.withLock { $0 = made }
                done.signal()
            }.start()
            let paused = reached.wait(timeout: .now() + 10) == .success
            during()
            release.signal()
            _ = done.wait(timeout: .now() + 20)
            return paused ? moves.withLock { $0 } : nil
        }
    }

    static func store(_ kind: APIKeys.Keychain.Kind) -> APIKeys.Keychain {
        var store = APIKeys.Keychain.inMemory()
        store.kind = kind
        return store
    }

    /// A store's calls of one kind made to wait, once armed, before they reach the store (a keychain slow to answer, a
    /// password asked for), until released.
    final class Gate: @unchecked Sendable {
        let reached = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        private let armed = Locked(initialState: false)

        func arm() { armed.withLock { $0 = true } }

        /// Waits here, the first time after `arm`, until released.
        func pass() {
            guard armed.withLock({ on in defer { on = false }; return on }) else { return }
            reached.signal()
            _ = release.wait(timeout: .now() + 20)
        }

        /// `items` whose writes wait here first.
        func writes(_ items: APIKeys.Keychain) -> APIKeys.Keychain {
            var store = items
            store.write = { [self] account, key, label, comment, ending, saved in
                pass()
                return items.write(account, key, label, comment, ending, saved)
            }
            return store
        }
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

    static func write(_ store: APIKeys.Keychain, _ key: String, ago: TimeInterval) {
        _ = store.write("openai", key, "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -ago))
    }

    @Test func aMoveLeavesAnAccountChangedSinceItWasAskedFor() throws {
        let changed = KeySync.ChangedHere()
        _ = changed.change("gemini", made: { _ in true }) { 0 }  // before the move was asked for: written
        let since = changed.now()
        #expect(try changed.write("gemini", since: since, unless: { false }) {} == .written)
        _ = changed.change("openai", made: { _ in true }) { 0 }
        var ran = false
        #expect(try changed.write("openai", since: since, unless: { false }) { ran = true } == .skipped)
        #expect(try changed.write("anthropic", since: since, unless: { true }) { ran = true } == .skipped)
        #expect(!ran)
        #expect(try changed.write("openai", since: changed.now(), unless: { false }) {} == .written)
    }

    /// Key sync off, the copy-back about to write iCloud Keychain's newer key over the login keychain's older one, the
    /// write not there yet: a save of that account here returns at once (it never waits for the copy-back's keychain
    /// calls), and stands, whichever of the two the keychain took last.
    @Test func aSaveWhileTheCopyBackWritesTheAccountNeverWaitsAndStands() throws {
        let gate = Gate(), login = Self.store(.legacy), synced = Self.store(.synced), replaced = Self.store(.legacy)
        Self.write(login, Self.key, ago: 3600)
        Self.write(synced, Self.newer, ago: 60)
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, quietLogin: gate.writes(login), syncing: true)
        gate.arm()
        let moves = Locked<KeySync.Moves?>(initialState: nil)
        let turned = Self.onThread {
            let made = try? stores.turn(syncing: false)
            moves.withLock { $0 = made }
        }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)
        let saved = Self.onThread { _ = stores.store.write("openai", "sk-test-saved-EXAMPLE", "AllInOneIME: OpenAI", "", "MPLE", Date()) }
        #expect(saved.wait(timeout: .now() + 2) == .success, "the save waited for the copy-back's keychain calls")
        gate.release.signal()
        #expect(turned.wait(timeout: .now() + 20) == .success)
        #expect(login.read("openai") == "sk-test-saved-EXAMPLE", "the copy-back wrote over the key saved here")
        #expect(replaced.read("openai") == Self.key && synced.read("openai") == Self.newer)
        #expect(moves.withLock { $0 }?.remaining == ["openai"])
    }

    /// The same, Remove… instead: the key and its replaced copy stay removed, iCloud Keychain's left for the other Macs.
    @Test func aRemoveWhileTheCopyBackWritesTheAccountStaysRemoved() throws {
        let gate = Gate(), login = Self.store(.legacy), synced = Self.store(.synced), replaced = Self.store(.legacy)
        Self.write(login, Self.key, ago: 3600)
        Self.write(synced, Self.newer, ago: 60)
        let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, quietLogin: gate.writes(login), syncing: true)
        gate.arm()
        let turned = Self.onThread { _ = try? stores.turn(syncing: false) }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)
        let removed = Self.onThread { _ = stores.store.delete("openai") }
        #expect(removed.wait(timeout: .now() + 2) == .success, "Remove… waited for the copy-back's keychain calls")
        gate.release.signal()
        #expect(turned.wait(timeout: .now() + 20) == .success)
        #expect(login.attributes("openai") == nil, "the copy-back put the removed key back")
        #expect(replaced.attributes("openai") == nil, "the removed key's replaced copy came back")
        #expect(synced.read("openai") == Self.newer)
    }

    /// Key sync off; Remove… took the key out of the login keychain and waits for the password to remove its replaced
    /// copy: neither the copy-back going on nor its retry puts the key back meanwhile.
    @Test func aRemoveStillBeingMadeIsLeftAloneByEveryCopyBack() throws {
        let gate = Gate(), login = Self.store(.legacy), synced = Self.store(.synced), replaced = Self.store(.legacy)
        Self.write(login, Self.key, ago: 3600)
        Self.write(synced, Self.newer, ago: 60)
        var asking = replaced
        asking.delete = { account in
            gate.pass()
            return replaced.delete(account)
        }
        let stores = KeySync.Stores(login: login, synced: synced, replaced: asking, quietReplaced: replaced)
        gate.arm()
        let removed = Self.onThread { _ = stores.store.delete("openai") }
        try #require(gate.reached.wait(timeout: .now() + 10) == .success)
        #expect(login.attributes("openai") == nil)
        let first = try stores.turn(syncing: false)
        let retried = try stores.turn(syncing: false, only: Set(first.remaining))
        #expect(login.attributes("openai") == nil, "a copy-back put back the key being removed")
        gate.release.signal()
        #expect(removed.wait(timeout: .now() + 20) == .success)
        #expect(login.attributes("openai") == nil && first.remaining == ["openai"] && retried.remaining == ["openai"])
    }

    /// Remove… between the moment the sync controller asked for the copy-back (`now`, before it read the marker's
    /// list) and the copy-back's start counts too: the key isn't copied back.
    @Test func aRemoveBeforeTheCopyBackStartsButAfterItWasAskedForCounts() throws {
        let login = Self.store(.legacy), synced = Self.store(.synced)
        Self.write(login, Self.key, ago: 3600)
        Self.write(synced, Self.newer, ago: 60)
        let stores = KeySync.Stores(login: login, synced: synced, replaced: Self.store(.legacy), syncing: true)
        let asked = stores.now()
        stores.turnOff()
        #expect(stores.store.delete("openai") == .ok)
        let moves = try stores.turn(syncing: false, only: ["openai"], since: asked)
        #expect(login.attributes("openai") == nil, "the copy-back put the removed key back")
        #expect(moves.remaining == ["openai"] && synced.read("openai") == Self.newer)
    }

    /// Key sync turned off (`turnOff`, the main thread) after a run read the config with it on: that run neither turns
    /// the routing on again nor moves a key; one asked for after it does.
    @Test func aMoveAskedForBeforeKeySyncWentOffDoesNotTurnItOn() throws {
        let login = Self.store(.legacy), synced = Self.store(.synced)
        Self.write(login, Self.key, ago: 60)
        let stores = KeySync.Stores(login: login, synced: synced, replaced: Self.store(.legacy))
        let asked = stores.now()
        stores.turnOff()
        #expect(!stores.start(syncing: true, since: asked))
        #expect(throws: KeySync.TurnedOff.self) { try stores.turn(syncing: true, since: asked) }
        #expect(!stores.syncing && synced.attributes("openai") == nil && login.read("openai") == Self.key)
        #expect(stores.start(syncing: false, since: asked))
        #expect(try stores.turn(syncing: true, since: stores.now()).moved == ["openai"])
        #expect(stores.syncing && synced.read("openai") == Self.key)
    }

    /// Key sync turned off while the move turning it on runs: it stops, the keys not moved yet left in the login keychain.
    @Test func turningKeySyncOffStopsAMoveIntoICloudKeychain() throws {
        let slow = SlowRead(), items = Self.store(.legacy), synced = Self.store(.synced)
        Self.write(items, Self.key, ago: 60)
        _ = items.write("gemini", "sk-test-gemini-EXAMPLE", "AllInOneIME: Gemini", "", "MPLE", Date(timeIntervalSinceNow: -60))
        let stores = KeySync.Stores(login: slow.wrap(items), synced: synced, replaced: Self.store(.legacy))
        let moves = try #require(slow.turn(stores, syncing: true) { stores.turnOff() })
        #expect(!stores.syncing && synced.accounts().isEmpty)
        #expect(items.read("openai") == Self.key && items.read("gemini") == "sk-test-gemini-EXAMPLE")
        #expect(moves.moved.isEmpty && moves.remaining == ["gemini", "openai"])
    }

    /// Turning key sync on, paused after reading the login keychain's key: Remove… there removes it everywhere, and the
    /// move doesn't put it into iCloud Keychain, nor keep a replaced copy of it.
    @Test func aKeyRemovedWhileTurningOnIsNotMovedIntoTheSyncedStore() throws {
        let slow = SlowRead(), items = Self.store(.legacy), synced = Self.store(.synced), replaced = Self.store(.legacy)
        _ = items.write("openai", Self.key, "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
        let stores = KeySync.Stores(login: slow.wrap(items), synced: synced, replaced: replaced)
        let moves = try #require(slow.turn(stores, syncing: true) {
            #expect(stores.syncing)
            #expect(stores.store.delete("openai") == .ok)
        })
        #expect(synced.attributes("openai") == nil, "the removed key was moved into iCloud Keychain")
        #expect(replaced.attributes("openai") == nil && items.attributes("openai") == nil)
        #expect(moves.moved.isEmpty && moves.remaining == ["openai"])
    }

    /// Turning key sync off: the store is the login keychain's from the start of the copy-back, a key not copied back
    /// yet not found there until it is.
    @Test func theCopyBackRoutesToTheLoginKeychainFromItsStart() throws {
        let slow = SlowRead(), items = Self.store(.synced), login = Self.store(.legacy)
        _ = items.write("openai", Self.key, "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
        let stores = KeySync.Stores(login: login, synced: slow.wrap(items), replaced: Self.store(.legacy), syncing: true)
        let moves = try #require(slow.turn(stores, syncing: false) {
            #expect(!stores.syncing)
            #expect(stores.store.attributes("openai") == nil)
        })
        #expect(moves.isComplete && moves.moved == ["openai"])
        #expect(stores.store.read("openai") == Self.key)
    }

    /// A Remove… refused during the copy-back (the login keychain asked for the password, and it was cancelled): the
    /// account is left to the next try, which copies iCloud Keychain's newer key back as any other.
    @Test func aRemoveThatFailedDuringTheCopyBackIsCopiedBackLater() throws {
        let slow = SlowRead(), items = Self.store(.synced), replaced = Self.store(.legacy)
        var login = Self.store(.legacy)
        _ = login.write("openai", Self.key, "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -3600))
        _ = items.write("openai", Self.newer, "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
        let refuses = Locked(initialState: true), delete = login.delete
        login.delete = { account in refuses.withLock { $0 } ? .failed(-128) : delete(account) }
        let stores = KeySync.Stores(login: login, synced: slow.wrap(items), replaced: replaced, syncing: true)
        let moves = try #require(slow.turn(stores, syncing: false) {
            #expect(stores.store.delete("openai") == .failed(-128))
        })
        refuses.withLock { $0 = false }
        #expect(moves.remaining == ["openai"] && login.read("openai") == Self.key)
        let retried = try stores.turn(syncing: false, only: Set(moves.remaining))
        #expect(retried.isComplete && login.read("openai") == Self.newer && replaced.read("openai") == Self.key)
        #expect(items.read("openai") == Self.newer)
    }
}
