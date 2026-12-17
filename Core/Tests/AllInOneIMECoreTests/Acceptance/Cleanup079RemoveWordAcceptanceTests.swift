import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, R7 ("Settings: one word for 'remove'") as the addendum after the
// review of group B widens it, the core's side, written from the spec (aio-notes/cleanup079/SPEC-r1.md, R7 and "Addendum
// after the review of group B") by a separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test
// looks wrong, say so in the PR.
//
//   - In es and fr, every live "Remove…" / "Couldn't remove…" entry of the core's catalog (and "Removed", the state after
//     Remove) uses Quitar / Retirer, never Eliminar / Supprimer: no translation of one holds the stem "elimin" (es) or
//     "supprim" (fr), in any case or inflection.
//   - In zh-Hans the core's settings document's remove actions say 移除: the button `action.removeKey` ("Remove…") and its
//     confirmation `confirm.removeKey` ("Remove “{name}”?"), as `confirm.removeItem` already does.
//   - The keychain failure (key `extensionKey.removeFailed`, the core's catalog) says 没能从钥匙串里移除.
// The app's catalog (Resources/Localizable.xcstrings) is checked the same way by the Mac file,
// Tests/AllInOneIMEMacTests/Acceptance/Cleanup079SettingsTextMacAcceptanceTests.swift.
//
// The second review widens it:
//   - In es and fr, every live entry whose English (the key, or its "en" text for a keyed entry) holds "remove" in any
//     case ("remove that source first", "this setting can't be removed", "Removed candidates") says no "elimin" / "supprim".
//     The one exception, named (`deletes`): an entry whose English says "delete" too says it of something else (the
//     uninstaller "removes it from your input sources, and deletes the input method"), where Eliminar / Supprimer is the
//     right word for the deleting; it is left out of this check.
//   - The settings document's `action.delete` and `confirm.delete` (custom commands' and AI command presets', which the
//     Mac calls Remove and which can be added back) say "Remove…" / 移除… and "Remove “{name}”?" / 移除「{name}」？; the
//     action's ID stays "delete" (the wire format).
//   - On Windows, the key store's failure says 无法从凭据管理器里移除.
struct Cleanup079RemoveWordAcceptanceTests {
    static let catalogURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Localizable.xcstrings")

    struct Entry {
        var key: String
        var english: String
        var chinese: String?
        var translations: [String: String]
    }

    static func liveEntries() throws -> [Entry] {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: catalogURL)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        return strings.compactMap { key, value in
            guard let entry = value as? [String: Any], entry["extractionState"] as? String != "stale" else { return nil }
            let translations = (entry["localizations"] as? [String: Any] ?? [:]).compactMapValues {
                (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
            }
            return Entry(key: key, english: translations["en"] ?? key, chinese: entry["comment"] as? String, translations: translations)
        }
    }

    static func isRemove(_ english: String) -> Bool {
        english.range(of: "remove", options: .caseInsensitive) != nil && english.range(of: "delete", options: .caseInsensitive) == nil
    }

    @Test func spanishAndFrenchSayQuitarAndRetirer() throws {
        let removes = try Self.liveEntries().filter { Self.isRemove($0.english) }
        try #require(removes.count >= 3, "the premise: the core's remove entries: \(removes.map(\.key))")
        var wrong: [String] = []
        for entry in removes.sorted(by: { $0.key < $1.key }) {
            if let es = entry.translations["es"], es.range(of: "elimin", options: .caseInsensitive) != nil {
                wrong.append("es \"\(entry.english)\": \(es)")
            }
            if let fr = entry.translations["fr"], fr.range(of: "supprim", options: .caseInsensitive) != nil {
                wrong.append("fr \"\(entry.english)\": \(fr)")
            }
        }
        #expect(wrong.isEmpty, "not Quitar / Retirer:\n\(wrong.joined(separator: "\n"))")
    }

    @Test func theSettingsDocumentsRemoveActionsSayYiChuInChinese() async {
        let chinese = await withInterfaceLanguage("zh") { UIText.settingsWindowStrings }
        #expect(chinese["action.removeKey"] == "移除…", "\(chinese["action.removeKey"] ?? "none")")
        #expect(chinese["confirm.removeKey"] == "移除「{name}」？", "\(chinese["confirm.removeKey"] ?? "none")")
        // Must not change: the confirmation of an item's Remove says it already; the English.
        #expect(chinese["confirm.removeItem"] == "移除「{name}」？", "\(chinese["confirm.removeItem"] ?? "none")")
        let english = await withInterfaceLanguage("en") { UIText.settingsWindowStrings }
        #expect(english["action.removeKey"] == "Remove…" && english["confirm.removeKey"] == "Remove “{name}”?", "\(english)")
    }

    @Test func theDocumentsDeleteActionSaysRemoveAndKeepsItsID() async {
        let chinese = await withInterfaceLanguage("zh") { UIText.settingsWindowStrings }
        #expect(chinese["action.delete"] == "移除…", "\(chinese["action.delete"] ?? "none")")
        #expect(chinese["confirm.delete"] == "移除「{name}」？", "\(chinese["confirm.delete"] ?? "none")")
        let english = await withInterfaceLanguage("en") { UIText.settingsWindowStrings }
        #expect(english["action.delete"] == "Remove…", "\(english["action.delete"] ?? "none")")
        #expect(english["confirm.delete"] == "Remove “{name}”?", "\(english["confirm.delete"] ?? "none")")
        // Must not change: the action's ID, the wire format's.
        #expect(SettingsAction.delete == "delete")
    }

    @Test func theWindowsKeyStoreFailureSaysYiChu() async {
        let windows = await withInterfaceLanguage("zh") { Platform.$override.withValue(Platform(terms: .windows)) { SettingsStore.couldntRemoveKey } }
        #expect(windows == "无法从凭据管理器里移除：", "\(windows)")
        let mac = await withInterfaceLanguage("zh") { Platform.$override.withValue(Platform(terms: .mac)) { SettingsStore.couldntRemoveKey } }
        #expect(mac == "无法从钥匙串里移除：", "\(mac)")
        let english = await withInterfaceLanguage("en") { Platform.$override.withValue(Platform(terms: .windows)) { SettingsStore.couldntRemoveKey } }
        #expect(english == "Couldn't remove it from the Credential Manager: ", "\(english)")
    }

    @Test func theKeychainFailureSaysYiChu() throws {
        let entry = try #require(try Self.liveEntries().first { $0.key == "extensionKey.removeFailed" }, "no entry extensionKey.removeFailed")
        #expect(entry.chinese == "没能从钥匙串里移除：", "its Chinese: \(entry.chinese ?? "none")")
        #expect(entry.english == "Couldn't remove it from the keychain: ", "its English: \(entry.english)")
    }
}
