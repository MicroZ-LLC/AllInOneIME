import Foundation

/// The language of the interface (the input method, AllInOneIME Settings and the installer): a language code
/// ("en", "zh-Hans", "fr", "pt-BR"), one of the `.lproj` folders the app ships. The config's `uiLanguage` if it names
/// one, else the first of the system's preferred languages (`Locale.preferredLanguages`: System Settings → General →
/// Language & Region) that the app ships (`pick`).
public enum InterfaceLanguage {
    /// The language codes that always ship: "en" and "zh-Hans".
    public static let builtIn = ["en", "zh-Hans"]

    /// The interface language for `preferred` (like `Locale.preferredLanguages`) among `shipped` codes
    /// (the bundle's localizations).
    ///
    /// The first preferred language that matches wins; none, English. Chinese is Simplified Chinese, or Traditional
    /// Chinese ("zh-Hant", "zh-TW", "zh-HK", "zh-MO") when that ships, else Simplified Chinese too: never a Traditional
    /// Chinese system in Simplified Chinese while Traditional ships. Other languages match the code with its region
    /// ("pt-BR"), else the language ("de-AT", "es-MX", "fr-CA" → "de", "es", "fr"), else another variant of the language
    /// in the same script ("pt-PT" → "pt-BR"): Portuguese written in Brazil reads better in Portugal than English does.
    public static func pick(preferred: [String], shipped: [String]) -> String {
        let shipped = shipped.filter { $0 != "Base" }
        for identifier in preferred {
            let tag = Tag(identifier)
            switch tag.language {
            case "zh":
                if tag.traditional, let hant = spelled("zh-Hant", in: shipped) { return hant }
                return spelled("zh-Hans", in: shipped) ?? "zh-Hans"
            case "en": return spelled("en", in: shipped) ?? "en"
            default:
                // Apple's matching, kept to the code itself, without a region, or without a script (not pt-PT for
                // pt-BR, nor es-MX for es-419, nor its fallback when nothing matches).
                let candidates = tag.candidates
                let matches = Bundle.preferredLocalizations(from: shipped, forPreferences: [tag.code])
                if let match = matches.first(where: { candidates.contains(Tag($0).code.lowercased()) }) { return match }
                for candidate in candidates {
                    if let match = shipped.first(where: { Tag($0).code.lowercased() == candidate }) { return match }
                }
                // Another variant of it: another region ("pt-PT" for "pt-BR"), in the same script where both say one.
                if let match = shipped.first(where: { variant in
                    let other = Tag(variant)
                    return other.language == tag.language && (other.script == nil || tag.script == nil || other.script == tag.script)
                }) { return match }
            }
        }
        return spelled("en", in: shipped) ?? "en"
    }

    /// A config value ("zh", "en", or a shipped code) → the code it means, or nil (follow the system).
    public static func code(forSetting value: String?, shipped: [String]) -> String? {
        switch value {
        case nil, ""?: return nil
        case "zh"?: return spelled("zh-Hans", in: shipped) ?? "zh-Hans"
        case "en"?: return spelled("en", in: shipped) ?? "en"
        case let value?: return spelled(value, in: shipped.filter { $0 != "Base" })
        }
    }

    /// The config value for `code`: "zh" and "en" for Simplified Chinese and English, as older versions write and
    /// read them; the code for the others.
    public static func setting(for code: String) -> String {
        switch code.lowercased() {
        case "zh-hans": return "zh"
        case "en": return "en"
        default: return code
        }
    }

    /// The interface language: the config's `uiLanguage` (`setting`) if it names one `app` ships, else the one
    /// `preferred` picks.
    public static func current(setting: String?, preferred: [String] = Locale.preferredLanguages,
                               app: Bundle = .main) -> String {
        let shipped = shipped(in: app)
        return code(forSetting: setting, shipped: shipped) ?? pick(preferred: preferred, shipped: shipped)
    }

    /// The languages `app` ships: the built-in ones and its other `.lproj` folders, in that order.
    public static func shipped(in app: Bundle = .main) -> [String] {
        builtIn + others(app.localizations).sorted()
    }

    /// Of `codes` (the `.lproj` folders, a catalog's languages), those besides the built-in ones (in any case) and Base.
    static func others(_ codes: some Sequence<String>) -> [String] {
        codes.filter { code in
            code != "Base" && !builtIn.contains { $0.caseInsensitiveCompare(code) == .orderedSame }
        }
    }

    /// Whether `code` is Chinese ("zh-Hans", "zh-Hant"): what only comes in Chinese and English (a plugin's summary, an
    /// update's notes) is Chinese then. The built-in codes are told without taking them apart (`Tag`): the panels ask as
    /// they draw.
    public static func isChinese(_ code: String) -> Bool {
        switch code {
        case "zh-Hans": return true
        case "en": return false
        default: return Tag(code).language == "zh"
        }
    }

    /// Whether `code` is Simplified Chinese ("zh-Hans", "zh-CN", "zh"), whose interface text is `tr`'s first argument
    /// and the fixed wording written next to it. Traditional Chinese ("zh-Hant") is not: its text is the catalog's. The
    /// built-in codes are told without taking them apart, as in `isChinese`.
    public static func isSimplifiedChinese(_ code: String) -> Bool {
        switch code {
        case "zh-Hans": return true
        case "en": return false
        default:
            let tag = Tag(code)
            return tag.language == "zh" && !tag.traditional
        }
    }

    /// The code of Simplified Chinese or English: for what only knows whether the interface is Chinese.
    public static func code(chinese: Bool) -> String { chinese ? "zh-Hans" : "en" }

    /// A language's name in that language, as the settings list it: "English", "简体中文", "Français".
    public static func name(_ code: String) -> String {
        let name = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// `code` as `shipped` spells it, matched without regard to case or "_" / "-"; nil when it doesn't ship.
    static func spelled(_ code: String, in shipped: [String]) -> String? {
        let wanted = Tag(code).code.lowercased()
        return shipped.first { Tag($0).code.lowercased() == wanted }
    }

    /// A language identifier taken apart: "zh_Hant_TW" → zh, hant, TW. Also how the characters Chinese is typed in read
    /// the system's languages (`ChineseCharacters.preferred`).
    public struct Tag {
        /// The identifier with "-" between its parts.
        let code: String
        /// Lowercased: "zh", "pt".
        public let language: String
        /// Lowercased: "hant".
        public let script: String?
        /// Uppercased: "TW".
        public let region: String?

        public init(_ identifier: String) {
            // Foundation's search only for an identifier with a "_" ("zh_Hant_TW"): most are written with "-".
            code = identifier.utf8.contains(UInt8(ascii: "_")) ? identifier.replacingOccurrences(of: "_", with: "-") : identifier
            let parts = code.split(separator: "-").map(String.init)
            language = parts.first?.lowercased() ?? ""
            script = parts.dropFirst().first { $0.count == 4 && $0.allSatisfy(\.isLetter) }?.lowercased()
            region = parts.dropFirst().first {
                ($0.count == 2 && $0.allSatisfy(\.isLetter)) || ($0.count == 3 && $0.allSatisfy(\.isNumber))
            }?.uppercased()
        }

        /// Traditional Chinese: written in Hant, or for Taiwan, Hong Kong or Macau without a script.
        public var traditional: Bool { script.map { $0 == "hant" } ?? ["TW", "HK", "MO"].contains(region ?? "") }

        /// What may match it, lowercased, best first: the code, the language with its script and region, with its
        /// region, with its script, and alone.
        var candidates: [String] {
            var candidates = [code.lowercased()]
            for parts in [[script, region], [region], [script], []] {
                let candidate = ([language] + parts.compactMap { $0 }).joined(separator: "-").lowercased()
                if !candidates.contains(candidate) { candidates.append(candidate) }
            }
            return candidates
        }
    }
}
