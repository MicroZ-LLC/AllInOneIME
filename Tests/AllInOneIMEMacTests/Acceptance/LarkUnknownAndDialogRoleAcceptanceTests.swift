import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct LarkUnknownAndDialogRoleAcceptanceTests {
    typealias Clock = LarkBrandedProbeAcceptanceTests.Clock

    static let dialogs: [(String, String)] = [("AXDialog", ""), ("AXAlertDialog", ""), ("AXSheet", ""),
                                             (kAXGroupRole as String, "AXDialog"), (kAXGroupRole as String, "AXSystemDialog")]

    static func page(role: String, subrole: String) -> LarkParts {
        var parts = LarkParts.bare()
        parts.besidePage = [LarkNode(depth: 0, role: role, subrole: subrole, frame: LarkLateDialogAcceptanceTests.elsewhere)]
        return parts
    }

    @Test(arguments: dialogs.indices)
    func aDialogElsewhereInThePageToldByItsRoleOrAnotherDialogSubroleGivesNoConversation(index: Int) {
        let (role, subrole) = Self.dialogs[index]
        let outcome = LarkPane.outcome(Self.page(role: role, subrole: subrole))
        LarkPane.expectNothing(outcome, "a part elsewhere with role \(role), subrole '\(subrole)'", because: LarkReason.dialog)
    }

    @Test func aPlainGroupElsewhereInThePageStillGivesTheConversation() {
        LarkPane.expectTranscript(LarkPane.outcome(Self.page(role: kAXGroupRole as String, subrole: "")), "a plain group elsewhere")
    }

    static let acme = "com.example.acme"
    static let bundle = URL(fileURLWithPath: "/nonexistent/Acme.app")

    final class Locator: @unchecked Sendable {
        private let lock = NSLock()
        private var calls = 0
        private var found: URL?
        var count: Int { lock.withLock { calls } }
        func install(_ url: URL) { lock.withLock { found = url } }
        func locate() -> URL? {
            lock.withLock {
                calls += 1
                return found
            }
        }
    }

    static func known(_ clock: Clock, _ locator: Locator) -> ChromiumApps.Known {
        ChromiumApps.Known(now: { clock.now }, listFrameworks: { _ in ["Squirrel.framework"] }, locate: { _ in locator.locate() })
    }

    @Test func anAppWhoseBundleCannotBeLocatedStaysUnsettledAndIsLocatedAgainOnlyAfterTheRetry() {
        let clock = Clock()
        let locator = Locator()
        let known = Self.known(clock, locator)
        #expect(known.isUnsettled(Self.acme), "an app that cannot be located is settled")
        #expect(known.listingFailed(Self.acme), "an app that cannot be located is not told as failed")
        #expect(locator.count == 1, "locate was asked \(locator.count) times at once")
        locator.install(Self.bundle)
        clock.advance(ChromiumApps.Known.retry - 1)
        #expect(known.isUnsettled(Self.acme) && known.listingFailed(Self.acme), "within the retry interval the answer changed")
        #expect(locator.count == 1, "locate was asked again within the retry interval: \(locator.count)")
        clock.advance(2)
        #expect(!known.isUnsettled(Self.acme), "after the retry interval the located app is unsettled")
        #expect(!known.listingFailed(Self.acme), "after the retry interval the located app is told as failed")
        #expect(locator.count == 2, "locate was asked \(locator.count) times, not twice")
    }

    @Test func aKnownBrowserIsSettledWithoutLocating() {
        let locator = Locator()
        let known = Self.known(Clock(), locator)
        #expect(!known.isUnsettled("com.google.Chrome") && !known.listingFailed("com.google.Chrome"), "a known browser is not settled")
        #expect(locator.count == 0, "locate was asked for a known browser")
    }

    @Test(arguments: [nil, ""] as [String?])
    func noBundleIDIsNeverUnsettled(id: String?) {
        let locator = Locator()
        let known = Self.known(Clock(), locator)
        #expect(!known.isUnsettled(id), "\(id == nil ? "nil" : "an empty id") is unsettled")
        #expect(locator.count == 0, "locate was asked for no id")
    }
}
