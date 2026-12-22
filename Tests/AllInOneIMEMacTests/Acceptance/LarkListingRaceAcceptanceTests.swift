import AllInOneIMEMac
import Foundation
import Testing

struct LarkListingRaceAcceptanceTests {
    static let chatID = "com.example.chat"
    static let bundle = URL(fileURLWithPath: "/nonexistent/Chat.app")

    final class Listings: @unchecked Sendable {
        private let lock = NSLock()
        private var calls = 0
        let entered = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        let gates = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]

        func enter() -> Int {
            let call = lock.withLock { () -> Int in
                calls += 1
                return calls
            }
            entered.signal()
            gates[call - 1].wait()
            return call
        }
    }

    static func unlisted(_ known: ChromiumApps.Known) throws -> Set<String> {
        let property = Mirror(reflecting: known.branded).children.first { $0.label == "unlisted" }
        let unlisted = try #require(property?.value as? [String: TimeInterval], "BrandedChromium has no stored property unlisted: [String: TimeInterval]")
        return Set(unlisted.keys)
    }

    static func wait(_ semaphore: DispatchSemaphore, _ what: String) throws {
        try #require(semaphore.wait(timeout: .now() + 30) == .success, "timed out waiting for \(what)")
    }

    @Test func aFailedListingThatEndsAfterASuccessfulOneNeverLeavesTheBundleUnlisted() throws {
        let listings = Listings()
        let known = ChromiumApps.Known(now: { 100 }, listFrameworks: { _ in
            listings.enter() == 1 ? ["Electron Framework.framework"] : nil
        }, locate: { $0 == Self.chatID ? Self.bundle : nil })
        for _ in 0..<2 {
            Thread.detachNewThread {
                _ = known.isElectron(Self.chatID)
                listings.done.signal()
            }
        }
        try Self.wait(listings.entered, "the first listing")
        try Self.wait(listings.entered, "the second listing")
        listings.gates[0].signal()
        try Self.wait(listings.done, "the successful lookup")
        listings.gates[1].signal()
        try Self.wait(listings.done, "the failed lookup")
        #expect(known.isElectron(Self.chatID) && known.isChromium(Self.chatID), "the successful kind was lost")
        #expect(!known.isWebViewHost(Self.chatID), "the bundle is told as a web view host")
        #expect(try !Self.unlisted(known).contains(Self.chatID), "a failed listing after a successful one left the bundle recorded as unlisted")
    }

    @Test func aFailedListingWithNoSuccessfulOneIsRecordedAsUnlisted() throws {
        let known = ChromiumApps.Known(now: { 100 }, listFrameworks: { _ in nil }, locate: { $0 == Self.chatID ? Self.bundle : nil })
        #expect(!known.isChromium(Self.chatID), "an app whose frameworks cannot be listed is told as Chromium")
        #expect(try Self.unlisted(known).contains(Self.chatID), "a failed listing with no kind cached was not recorded")
    }
}
