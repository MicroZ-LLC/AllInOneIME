import Foundation
@testable import AllInOneIMECore

/// 0.6.4 added a rule about live data (the weather, news, prices …) at the end of @question's system prompt
/// (`Prompt.liveDataRule`), and 0.7.8 one about the versions to insert after it (`Prompt.draftsRule`). The acceptance
/// tests' goldens are what release 0.6.3 sent, without them: `strip` takes them out of a request before it is compared
/// with them, so everything else is still checked byte for byte.
enum LiveDataRule {
    static let added = " " + Prompt.liveDataRule + " " + Prompt.draftsRule

    static func strip(_ text: String) -> String { text.replacingOccurrences(of: added, with: "") }
    static func strip(_ data: Data) -> Data { Data(strip(String(decoding: data, as: UTF8.self)).utf8) }
}
