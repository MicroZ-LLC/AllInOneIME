import Foundation
import Testing

struct MagicKeyRoundNineDocsAcceptanceTests {
    static func squashed(_ path: String) throws -> String {
        try MagicKeyDocsAcceptanceTests.read(path).components(separatedBy: .whitespacesAndNewlines).joined()
    }

    static let pages = ["docs/settings.md", "docs/zh-CN/settings.md"]

    @Test func neitherSettingsPageOffersATryHint() throws {
        for path in Self.pages {
            let text = try Self.squashed(path)
            #expect(!text.contains("Try⌥␣"), "\(path) still says Try ⌥␣")
            #expect(!text.contains("试试⌥␣"), "\(path) still says 试试 ⌥␣")
        }
    }

    @Test func noDocQuotesTheHintOrTheOldTexts() throws {
        for path in try MagicKeyDocsAcceptanceTests.markdownFiles() {
            let text = try Self.squashed(path)
            for old in ["Try⌥␣.", "试试⌥␣。", "行首打~也行", "行首打~仍可用。", "Nothingarrived:", "什么也没收到", "Saved,butSpotlightstilluses"] {
                #expect(!text.contains(old), "\(path) still says \(old)")
            }
        }
    }

    @Test func theEnglishPageNamesTheNewTexts() throws {
        let text = try Self.squashed("docs/settings.md")
        for part in ["That key combination didn't arrive. macOS or another app may use it.", "Saved. Spotlight still uses ⌘␣; turn it off in System Settings.",
                     "Press Esc to cancel."] {
            #expect(text.contains(part.components(separatedBy: .whitespaces).joined()), "docs/settings.md does not say \"\(part)\"")
        }
        let flat = try MagicKeyDocsAcceptanceTests.read("docs/settings.md").components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        #expect(flat.contains("**Open Keyboard Shortcuts**"), "the turn-off-failed button is not named")
        #expect(flat.contains("dimmed"), "the dimmed field and chip are not described")
        #expect(flat.contains("in the middle") && flat.contains("VoiceOver"), "the shortened long name and VoiceOver are not described")
    }

    @Test func theChinesePageNamesTheNewTexts() throws {
        let text = try Self.squashed("docs/zh-CN/settings.md")
        let parts = ["没有收到这个组合键。可能被 macOS 或别的 App 占用了。", "按下组合键（最多两个键）…", "也可在行首输入 ~", "仍可在行首输入 ~。", "按 Esc 取消。"]
        for part in parts {
            #expect(text.contains(part.components(separatedBy: .whitespaces).joined()), "docs/zh-CN/settings.md does not say \"\(part)\"")
        }
        #expect(text.contains("已保存。聚焦仍在用⌘␣，请在系统设置里关掉它。"), "the turn-off-failed text is not named")
        #expect(text.contains("中间"), "the shortened long name is not described")
    }

    @Test func theChineseCardExampleOfATakenCombinationIsTheNewText() throws {
        let text = try Self.squashed("docs/zh-CN/settings.md")
        #expect(text.range(of: "占用了[⌘⌥⌃⇧]+␣。仍可在行首输入~。", options: .regularExpression) != nil, "no zh card example of a taken combination")
    }
}
