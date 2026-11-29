import Foundation
import Testing
@testable import AllInOneIMECore

/// A save or Remove… on this Mac while keys move (`KeySync.ChangedHere`, `Stores.turn`), beyond the acceptance tests'
/// copy-back: the marks' lifetime, the move into iCloud Keychain, and a Remove… that fails. The move is paused inside a
/// read of `from`'s key, as a slow keychain or a password prompt would; all in memory.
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

    @Test func marksAreKeptOnlyWhileKeysMove() {
        let changed = KeySync.ChangedHere()
        changed.mark("openai")  // before any move: forgotten
        changed.begin()
        #expect(changed.unlessChanged("openai") {})
        changed.mark("openai")
        var ran = false
        #expect(!changed.unlessChanged("openai") { ran = true })
        #expect(!ran)
        #expect(changed.unlessChanged("gemini") {})
        changed.end()
        #expect(changed.unlessChanged("openai") {})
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
