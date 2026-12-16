import Foundation
import Testing
@testable import AllInOneIMECore

/// The owner, 2026-12-15: `@reply` in Gmail in Chrome, on an email in English and Traditional Chinese, gave three
/// replies in Dutch. The window's read (buttons, names, addresses, two languages) made the language guess misfire, and
/// `<reply_language>` told the model to write in it. The window's text (`window`) and the screenshot's whole text
/// (`screenshot`) no longer name the reply language; only the message itself does: the other party's last messages in
/// a screenshot (`them`), the message, the selection, the field after the caret. Without a name the prompt already says
/// "in the language the other party writes in".
struct ReplyLanguageFromWindowTests {
    /// A Gmail pane as the window read gives it: interface words, a name, an address, English and Traditional Chinese.
    let gmailPane = """
        Reply
        Forward
        Alex
        Sent Mail - alex@example.com - Gmail
        Hi, can we move the meeting to Friday?
        週五下午三點可以嗎？
        Thanks, Alex
        """

    /// `ReplyContext.make` for a cloud provider (a non-Apple one: the limits don't matter here), with the stub detector.
    func replyContext(selection: String? = nil, message: String? = nil, screen: ScreenText? = nil, window: String? = nil,
                      field: FieldText? = nil) -> ReplyContext {
        var platform = Platform()
        platform.languages = WindowMisreadLanguages()
        return Platform.$override.withValue(platform) {
            ReplyContext.make(intent: "", selection: selection, message: message, screen: screen, window: window,
                              field: field, provider: .bedrock)
        }
    }

    /// How many times `<reply_language>` is in `prompt`.
    func namedCount(_ prompt: String) -> Int { prompt.components(separatedBy: "<reply_language>").count - 1 }

    // MARK: - The window alone names no language

    @Test func aWindowReadAloneNamesNoLanguage() {
        let context = replyContext(window: gmailPane)
        #expect(context.language == nil, "the window named \(String(describing: context.language))")
        let prompt = Prompt.replyMessage(context)
        #expect(!prompt.contains("<reply_language>"), "\(prompt)")
        // The window is still context: the model reads the email from it and replies in its language.
        #expect(prompt.contains("<window>") && prompt.contains("週五下午三點可以嗎？"), "\(prompt)")
        #expect(Prompt.replySystem(tone: .formal, appClass: .mail).contains("in the language the other party writes in"))
    }

    // MARK: - With the message itself, it names the language, not the window

    @Test func theMessageNamesTheLanguageNotTheWindow() {
        let context = replyContext(message: "金曜日の会議、午後に変更できますか？", window: gmailPane)
        #expect(context.language == "Japanese", "\(String(describing: context.language))")
        let prompt = Prompt.replyMessage(context)
        #expect(prompt.contains("<reply_language>Japanese</reply_language>") && namedCount(prompt) == 1, "\(prompt)")
        #expect(!prompt.contains("Dutch"), "\(prompt)")
    }

    @Test func theSelectionNamesTheLanguageNotTheWindow() {
        let context = replyContext(selection: "Bonjour, on peut décaler la réunion à vendredi ?", window: gmailPane)
        #expect(context.language == "French", "\(String(describing: context.language))")
        #expect(namedCount(Prompt.replyMessage(context)) == 1)
    }

    @Test func theFieldAfterTheCaretNamesTheLanguageNotTheWindow() {
        let field = FieldText(before: "", after: "> 金曜日の会議、午後に変更できますか？")
        let context = replyContext(window: gmailPane, field: field)
        #expect(context.language == "Japanese", "\(String(describing: context.language))")
    }

    // MARK: - The screenshot: the other party's messages name it, its whole text doesn't

    @Test func theOtherPartysMessagesInAScreenshotStillNameTheLanguage() {
        let transcript = ChatTranscript(messages: [
            .init(speaker: .them, text: "金曜日でも大丈夫ですか？"),
            .init(speaker: .me, text: "Let me check"),
        ], labelled: true)
        let context = replyContext(screen: ScreenText(transcript: transcript), window: gmailPane)
        #expect(context.language == "Japanese", "\(String(describing: context.language))")
    }

    /// A labelled transcript with none of the other party's messages (the public init allows it; `ChatTranscript.make`
    /// labels only when both sides are there): its whole text is the user's own, which names nothing.
    @Test func aScreenshotsWholeTextNamesNoLanguage() {
        let transcript = ChatTranscript(messages: [.init(speaker: .me, text: "Bonjour, à vendredi alors")], labelled: true)
        let context = replyContext(screen: ScreenText(transcript: transcript))
        #expect(context.screenshot != nil)
        #expect(context.language == nil, "the screenshot named \(String(describing: context.language))")
    }

    // MARK: - Unchanged: the message, the selection, the field after the caret, each alone

    @Test func theMessageSelectionAndFieldStillEachNameTheirLanguage() {
        #expect(replyContext(message: "金曜日の会議、午後に変更できますか？").language == "Japanese")
        #expect(replyContext(selection: "Bonjour, on peut décaler la réunion à vendredi ?").language == "French")
        #expect(replyContext(field: FieldText(before: "Sure, ", after: "Can we meet on Friday?")).language == "English")
        // The user's own draft before the caret names nothing.
        #expect(replyContext(field: FieldText(before: "金曜日の会議", after: "")).language == nil)
    }

    // MARK: - Chinese in the window names Chinese, in the user's characters

    /// Like `replyContext`, with a detector that answers `code` (0.9) for a text without kana, and the user's characters.
    func chineseContext(code: String, chinese: ChineseCharacters, message: String? = nil, window: String? = nil,
                        screen: ScreenText? = nil) -> ReplyContext {
        var platform = Platform()
        platform.languages = FixedLanguage(code: code)
        return Platform.$override.withValue(platform) {
            ReplyContext.make(intent: "", selection: nil, message: message, screen: screen, window: window,
                              field: nil, provider: .bedrock, chinese: chinese)
        }
    }

    @Test func aSimplifiedChineseWindowNamesSimplifiedChinese() {
        let context = chineseContext(code: "zh-Hans", chinese: .simplified, window: "周五下午三点可以吗？")
        #expect(context.language == "Simplified Chinese", "\(String(describing: context.language))")
    }

    @Test func aTraditionalChineseWindowNamesTheUsersTaiwanCharacters() {
        let context = chineseContext(code: "zh-Hant", chinese: .taiwan, window: "週五下午三點可以嗎？")
        #expect(context.language == "Traditional Chinese (Taiwan)", "\(String(describing: context.language))")
    }

    @Test func aSimplifiedChineseWindowStillNamesTheUsersTaiwanCharacters() {
        let context = chineseContext(code: "zh-Hans", chinese: .taiwan, window: "周五下午三点可以吗？")
        #expect(context.language == "Traditional Chinese (Taiwan)", "\(String(describing: context.language))")
    }

    @Test func aChineseScreenshotTextNamesChineseInTheUsersCharacters() {
        let transcript = ChatTranscript(messages: [.init(speaker: .me, text: "周五可以吗")], labelled: true)
        let context = chineseContext(code: "zh-Hans", chinese: .taiwan, screen: ScreenText(transcript: transcript))
        #expect(context.language == "Traditional Chinese (Taiwan)", "\(String(describing: context.language))")
    }

    @Test func aJapaneseMessageBeatsAChineseWindow() {
        let context = chineseContext(code: "zh-Hans", chinese: .simplified, message: "金曜日の会議、午後に変更できますか？",
                                     window: "周五下午三点可以吗？")
        #expect(context.language == "Japanese", "\(String(describing: context.language))")
    }

    @Test func aDutchWindowWithAChineseSettingNamesNothing() {
        let context = chineseContext(code: "nl", chinese: .simplified, window: "Verzenden en ontvangen")
        #expect(context.language == nil, "\(String(describing: context.language))")
    }
}

/// Calls a window read Dutch, sure of it, as NaturalLanguage did on the Gmail pane; a text with kana Japanese, with
/// "Bonjour" French, anything else English, all as sure (0.9 ≥ `ReplyContext.languageConfidence`), so which source
/// named the language shows in the name.
fileprivate struct WindowMisreadLanguages: LanguageIdentifier {
    func dominantLanguage(of text: String, among candidates: [String]) -> (code: String, confidence: Double)? {
        if text.contains("Gmail") { return ("nl", 0.9) }
        if text.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return ("ja", 0.9) }
        if text.contains("Bonjour") { return ("fr", 0.9) }
        return ("en", 0.9)
    }
}

/// Answers `code` (0.9) for any text with no kana; a text with kana is Japanese.
fileprivate struct FixedLanguage: LanguageIdentifier {
    let code: String
    func dominantLanguage(of text: String, among candidates: [String]) -> (code: String, confidence: Double)? {
        if text.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return ("ja", 0.9) }
        return (code, 0.9)
    }
}
