import Foundation
import Testing

enum MagicKeyRoundSevenCatalog {
    static let languages = ["en", "zh-Hans", "de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"]
    static let others = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"]

    static let url = Cleanup079MacText.repository.appendingPathComponent("Resources/Localizable.xcstrings")

    static func strings() throws -> [String: [String: Any]] {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        return strings.compactMapValues { $0 as? [String: Any] }
    }

    static func isLive(_ entry: [String: Any]) -> Bool { entry["extractionState"] as? String != "stale" }

    static func liveEntry(_ key: String) throws -> [String: Any]? {
        guard let entry = try strings()[key], isLive(entry) else { return nil }
        return entry
    }

    static func translations(_ entry: [String: Any]) -> [String: String] {
        (entry["localizations"] as? [String: Any] ?? [:]).compactMapValues {
            (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }
    }

    static func states(_ entry: [String: Any]) -> [String: String] {
        (entry["localizations"] as? [String: Any] ?? [:]).compactMapValues {
            (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["state"] as? String
        }
    }

    static func text(_ key: String, in language: String) throws -> String {
        let entry = try #require(try liveEntry(key), "no live catalog entry \"\(key)\"")
        switch language {
        case "en": return key
        case "zh-Hans": return try #require(entry["comment"] as? String, "no Chinese for \"\(key)\"")
        default: return try #require(translations(entry)[language], "no \(language) for \"\(key)\"")
        }
    }
}
