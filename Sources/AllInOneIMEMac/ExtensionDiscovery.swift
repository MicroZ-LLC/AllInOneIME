import Foundation
import AllInOneIMECore

extension ExtensionStore {
    public static func discover(spotlight: Spotlight = Spotlight(until: .now() + 20)) -> [String] {
        guard let data = spotlight.mdfind([query]) else { return [] }
        return folders(fromSpotlight: String(decoding: data, as: UTF8.self))
    }

    static let query = "kMDItemTextContent == \"*@raycast.schemaVersion*\"c"
}
