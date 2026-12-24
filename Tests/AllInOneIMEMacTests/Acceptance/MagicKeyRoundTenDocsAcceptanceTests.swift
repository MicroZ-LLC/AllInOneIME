import Foundation
import Testing

struct MagicKeyRoundTenDocsAcceptanceTests {
    static func flat(_ path: String) throws -> String {
        try MagicKeyRoundEightDocsAcceptanceTests.flat(path)
    }

    static func squashed(_ path: String) throws -> String {
        try MagicKeyRoundNineDocsAcceptanceTests.squashed(path)
    }

    static let englishTexts = [
        "Press a symbol or a key combination…", "A symbol works at line start, a key combination anywhere.",
        "Raycast may use ⌥␣.",
        "In text fields it opens AllInOneIME; elsewhere, the other app.",
        "Without Accessibility, it opens the other app in text fields too.",
        "That key combination didn't arrive. macOS or another app may use it.",
        "Saved. Spotlight still uses ⌘␣; turn it off in System Settings.",
        "⌃A edits text and controls terminals.",
    ]

    static let chineseTexts = [
        "按一个符号或组合键…", "符号在行首能用，组合键在哪里都能用。",
        "Raycast 可能占用了 ⌥␣。",
        "在文本框里它打开 AllInOneIME，在别处仍打开那个 App。",
        "没有『辅助功能』权限，在文本框里它也打开那个 App。",
        "没有收到这个组合键。可能被 macOS 或别的 App 占用了。",
        "已保存。聚焦仍在用 ⌘␣，请在系统设置里关掉它。",
        "⌃A 是文本编辑和终端的快捷键。",
    ]

    @Test func theEnglishSettingsPageHasTheRoundTenTexts() throws {
        let text = try Self.squashed("docs/settings.md")
        for part in Self.englishTexts {
            #expect(text.contains(part.components(separatedBy: .whitespaces).joined()), "docs/settings.md does not say \"\(part)\"")
        }
    }

    @Test func theChineseSettingsPageHasTheRoundTenTexts() throws {
        let text = try Self.squashed("docs/zh-CN/settings.md")
        for part in Self.chineseTexts {
            #expect(text.contains(part.components(separatedBy: .whitespaces).joined()), "docs/zh-CN/settings.md does not say \"\(part)\"")
        }
    }

    @Test func neitherSettingsPageStillHasAnOldText() throws {
        let old = ["Change it in Raycast", "Another app may be using it.", "Turn off Spotlight's", "Press a key combination…",
                   "请在 Raycast 里改掉", "可能被别的 App 占用了", "请在系统设置里关掉聚焦的", "请按组合键…", "用于编辑文本和终端",
                   "Change it there", "you change it in that app", "changed in that app", "请在该 App 里改掉", "到那个 App 里改"]
        for path in ["docs/settings.md", "docs/zh-CN/settings.md"] {
            let text = try Self.squashed(path)
            for part in old { #expect(!text.contains(part.components(separatedBy: .whitespaces).joined()), "\(path) still says \"\(part)\"") }
        }
    }

    @Test func noDocAndNoChangeFragmentStillHasAnOldText() throws {
        let old = ["Change it in Raycast", "Another app may be using it.", "Turn off Spotlight's", "Press a key combination…",
                   "请在 Raycast 里改掉", "可能被别的 App 占用了", "请在系统设置里关掉聚焦的", "请按组合键…", "用于编辑文本和终端",
                   "Change it there", "you change it in that app", "changed in that app", "请在该 App 里改掉", "到那个 App 里改"]
        let fragments = try FileManager.default.contentsOfDirectory(atPath: MagicKeyDocsAcceptanceTests.root.appendingPathComponent("changes").path)
            .filter { $0.hasSuffix(".md") && $0 != "README.md" }.map { "changes/" + $0 }
        var texts = try (MagicKeyDocsAcceptanceTests.markdownFiles() + fragments).map { (path: $0, text: try Self.squashed($0)) }
        for changelog in ["CHANGELOG.md", "CHANGELOG.zh-CN.md"] {
            let notes = try MagicKeyRoundEightDocsAcceptanceTests.notes(changelog)
            texts.append((path: "\(changelog), 0.7.9", text: MagicKeyRoundEightDocsAcceptanceTests.squash(notes)))
        }
        for (path, text) in texts {
            for part in old { #expect(!text.contains(part.components(separatedBy: .whitespaces).joined()), "\(path) still says \"\(part)\"") }
        }
    }

    @Test func theEnglishPageDescribesTheWarningTheLongNameAndTheWideSpaceKey() throws {
        let text = try Self.flat("docs/settings.md")
        #expect(text.contains("in the middle") && text.contains("VoiceOver"), "the shortened long name and VoiceOver are not described")
        #expect(text.contains("16"), "the 16 characters that stay are not named")
        #expect(text.contains("parenthes"), "the dropped parenthetical is not described")
        #expect(text.contains("warning"), "the warning triangle is not described")
        #expect(text.contains("three keys wide"), "the wide Space key is not described")
        #expect(text.contains("1.5×"), "the 1.5× open box is not described")
    }

    @Test func theChinesePageDescribesTheLongNameAndTheWideSpaceKey() throws {
        let text = try Self.flat("docs/zh-CN/settings.md")
        #expect(text.contains("中间"), "the shortened long name is not described")
        #expect(text.contains("16"), "the 16 characters that stay are not named")
        #expect(text.contains("括号"), "the dropped parenthetical is not described")
        #expect(text.contains("三个键"), "the wide Space key is not described")
        #expect(text.contains("1.5"), "the 1.5× open box is not described")
    }
}
