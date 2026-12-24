import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyRoundTenAppCatalogAcceptanceTests {
    @Test func theOldRecordingTextIsAbsentNotStale() throws {
        let strings = try MagicKeyRoundSevenCatalog.strings()
        #expect(strings["Press a key combination…"] == nil, "\"Press a key combination…\" is still in the app catalog")
        #expect(!strings.keys.contains { $0.hasPrefix("Press a key combination") })
    }
}
