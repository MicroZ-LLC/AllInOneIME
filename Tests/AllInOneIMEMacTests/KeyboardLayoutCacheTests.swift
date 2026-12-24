import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized) @MainActor
struct KeyboardLayoutCacheTests {
    final class Lookups: @unchecked Sendable {
        private let lock = NSLock()
        private var made = 0
        var count: Int { lock.withLock { made } }
        func add() { lock.withLock { made += 1 } }
    }

    @Test func aLayoutIsLookedUpOnceUntilTheInputSourcesChange() {
        let cache = KeyboardLayout.Cache.shared
        let before = cache.lookUp
        defer { cache.lookUp = before }
        let lookups = Lookups()
        cache.lookUp = { _ in
            lookups.add()
            return KeyboardLayout.current()
        }
        for _ in 0..<5 { _ = KeyboardLayout.cached(id: "com.example.keylayout.Test") }
        #expect(lookups.count == 1, "keys after the first take the layout kept: \(lookups.count)")
        cache.forget()
        for _ in 0..<5 { _ = KeyboardLayout.cached(id: "com.example.keylayout.Test") }
        #expect(lookups.count == 2, "looked up once more: \(lookups.count)")
    }

    @Test func aLayoutNotInstalledIsLookedUpOnceToo() {
        let cache = KeyboardLayout.Cache.shared
        let before = cache.lookUp
        defer { cache.lookUp = before }
        let lookups = Lookups()
        cache.lookUp = { _ in
            lookups.add()
            return nil
        }
        for _ in 0..<3 { #expect(KeyboardLayout.cached(id: "com.example.keylayout.Missing") == nil) }
        #expect(lookups.count == 1)
    }
}
