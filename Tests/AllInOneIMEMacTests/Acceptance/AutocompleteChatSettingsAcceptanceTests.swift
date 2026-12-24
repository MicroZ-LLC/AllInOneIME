@testable import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct AutocompleteChatSettingsAcceptanceTests {
    typealias Child = AutocompleteChatSettingsChild

    struct State: CustomTestStringConvertible, Sendable {
        var language: String
        var window = true
        var hiding = true
        var autocomplete = true
        var provider = Provider.anthropic
        var key: String { "\(language) \(provider.rawValue) \(autocomplete) \(window) \(hiding)" }
        var testDescription: String {
            "\(language), \(provider.rawValue), autocomplete \(autocomplete), window switch \(window), hiding \(hiding)"
        }

        var sentences: [String] {
            let english = language == "en"
            var all = [english ? "Each pause sends the text near the caret to Claude API · claude-haiku-5-5"
                               : "每次停顿会把光标附近的文字发给 Claude API · claude-haiku-5-5"]
            if window {
                all.append(english ? "In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included"
                                   : "在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的")
            }
            if hiding { all.append(english ? "Hidden words are removed first" : "隐藏词会先去掉") }
            return all
        }

        var switchText: String {
            guard sentences.count > 1 else { return sentences[0] }
            return language == "en" ? sentences.joined(separator: ". ") + "." : sentences.joined(separator: "。") + "。"
        }

        var cardText: String { switchText.replacingOccurrences(of: " · claude-haiku-5-5", with: "") }

        var privacyLine: String {
            language == "en" ? "While autocomplete is on, each pause also sends a chat app's last messages, other people's included. Turn this off to stop that."
                             : "续写打开时，每次停顿还会发送聊天 App 里最近的几条消息，包括别人发的。关掉这个开关就不发。"
        }

        var config: Config {
            var config = Config.default
            config.uiLanguage = language
            config.provider = provider
            config.anthropic.model = "claude-haiku-5-5"
            config.agentPageContext = window
            config.redaction.enabled = hiding
            return config
        }
    }

    static let cloud = ["en", "zh"].flatMap { language in
        [(true, true), (true, false), (false, true), (false, false)].map { State(language: language, window: $0.0, hiding: $0.1) }
    }

    static let onThisMac = ["en", "zh"].flatMap { language in
        [Provider.apple, .hosted].map { State(language: language, provider: $0) }
    }

    func told(_ state: State) throws -> Child.Told {
        try #require(try Child.report.get()[state.key], "the child told nothing for \(state.key)")
    }

    @Test func p23_theWholeTextIsTheSpecs() {
        #expect(State(language: "en").switchText == "Each pause sends the text near the caret to Claude API · claude-haiku-5-5. In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included. Hidden words are removed first.")
        #expect(State(language: "en").cardText == "Each pause sends the text near the caret to Claude API. In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included. Hidden words are removed first.")
        #expect(State(language: "zh").cardText == "每次停顿会把光标附近的文字发给 Claude API。在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的。隐藏词会先去掉。")
        #expect(State(language: "zh").switchText == "每次停顿会把光标附近的文字发给 Claude API · claude-haiku-5-5。在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的。隐藏词会先去掉。")
    }

    @Test(arguments: cloud)
    func p23_settingsCommonShowsTheWholeText(state: State) throws {
        for autocomplete in [true, false] {
            var state = state
            state.autocomplete = autocomplete
            let common = try told(state).common
            let shown = common.filter { $0.text == state.switchText }
            #expect(shown.count == 1 && shown.allSatisfy { $0.lines == nil }, "\(common)")
        }
    }

    @Test(arguments: cloud)
    func p23_theMenuBarCardShowsTheWholeTextUncutWithoutTheModel(state: State) throws {
        let card = try told(state).card
        let shown = card.filter { $0.text == state.cardText }
        #expect(shown.count == 1, "\(card)")
        #expect(card.map(\.text).filter { $0.contains("claude-haiku-5-5") } == ["Claude API · claude-haiku-5-5"], "only the tooltip names the model: \(card)")
        #expect(shown.allSatisfy { $0.lines == nil }, "cut after \(shown.first?.lines ?? 0) lines")
        #expect(card.contains { $0.lines != nil }, "premise: a limit on the lines of another text of the card isn't seen")
    }

    @Test(arguments: cloud)
    func p23_theInputMenuHasOneDisabledItemForEachSentenceEachWhole(state: State) throws {
        let menu = try told(state).menu
        #expect(menu.filter(\.destination).map(\.title) == state.sentences, "\(menu.map(\.title))")
        #expect(menu.filter(\.destination).allSatisfy { !$0.enabled })
        #expect(menu.dropFirst().prefix(state.sentences.count).allSatisfy { $0.destination }, "not under the switch: \(menu.map(\.title))")
    }

    @Test(arguments: cloud)
    func p23_theSettingsSearchsChangeRowSaysTheWholeText(state: State) throws {
        let row = try #require(AIConfig.checkAutocomplete(.bool(true), in: state.config, text: AIConfig.Text(language: state.language == "zh" ? "zh-Hans" : state.language)))
        let new = try #require(row.new)
        #expect(new.hasSuffix((state.language == "en" ? ". " : "。") + state.switchText), "\(new)")
        let page = try AuditCSource.code("Sources/AllInOneIME/AssistantPage.swift")
        let rows = try AuditCSource.block(page, "private func previewRow(")
        #expect(rows.contains("(row.new ?? \"\")") && !rows.contains("lineLimit"), "\(rows)")
    }

    @Test(arguments: cloud)
    func p23_theLineAfterTheChangeSaysTheWholeText(state: State) throws {
        let after = try told(state).afterChange
        #expect(after == (state.language == "en" ? ". " : "。") + state.switchText)
        let page = try AuditCSource.code("Sources/AllInOneIME/AssistantPage.swift")
        let shown = try #require(try AuditCSource.block(page, "if let applied = assistant.applied").components(separatedBy: "if let connection").first)
        #expect(shown.contains("applied") && !shown.contains("lineLimit"), "\(shown)")
    }

    @Test(arguments: onThisMac)
    func p23_withTheModelOnThisMacNoPlaceSaysThatMessagesGo(state: State) throws {
        let told = try told(state)
        let all = (told.common + told.card).map(\.text) + told.menu.map(\.title) + [told.afterChange]
        let words = state.language == "en" ? ["Each pause sends", "the last messages go too"] : ["每次停顿会把", "最近的几条消息也一起发"]
        #expect(!all.contains { text in words.contains { text.contains($0) } }, "\(all)")
        #expect(told.menu.filter(\.destination).count == (state.provider == .hosted ? 1 : 0), "\(told.menu.map(\.title))")
        if state.provider == .apple { #expect(told.afterChange == "") }
    }

    @Test(arguments: ["en", "zh"])
    func p24_theLineInPrivacyShowsOnlyWhileMessagesCanGo(language: String) throws {
        for provider in [Provider.anthropic, .apple, .hosted] {
            for (autocomplete, window) in [(true, true), (true, false), (false, true), (false, false)] {
                for hiding in [true, false] {
                    let state = State(language: language, window: window, hiding: hiding, autocomplete: autocomplete, provider: provider)
                    let count = try told(state).privacy.filter { $0.text == state.privacyLine }.count
                    #expect(count == (provider == .anthropic && autocomplete && window ? 1 : 0), "\(state): \(count) times")
                }
            }
        }
    }

    @Test(arguments: ["en", "zh"])
    func p24_theLineStandsWholeRightUnderTheNoteWhichHasNotChanged(language: String) throws {
        let state = State(language: language)
        let shown = try told(state).privacy
        let at = try #require(shown.firstIndex { $0.text == state.privacyLine }, "no line: \(shown.map(\.text))")
        try #require(at >= 2)
        #expect(shown[at].lines == nil)
        #expect(shown[at - 2].text == (language == "en" ? "@ reads the window in front and the Chrome page" : "@ 读眼前的窗口和 Chrome 的网页"))
        #expect(shown[at - 1].text == (language == "en"
            ? "After @, this Mac reads the text you can see in the window you type in (never a password field, no screen capture). It leaves the Mac only with a request that takes it; @agent and @reply also take the Chrome page. Needs Accessibility."
            : "打 @ 以后，这台 Mac 会读你打字的那个窗口里看得到的文字（不读密码框，不截屏）。只有带上它的请求才把它发出去；@agent 和 @reply 也带上 Chrome 的网页。需要「辅助功能」权限。"))
    }

    @Test(arguments: cloud)
    func v6_settingsAISaysUnderTheServiceWhatAutocompleteSends(state: State) throws {
        let shown = try told(state).ai
        let at = try #require(shown.firstIndex { $0.text == state.switchText }, "no such row: \(shown.map(\.text))")
        #expect(shown[at].lines == nil)
        #expect(at > 1 && shown[at - 1].text == (state.language == "en" ? "Autocomplete (Beta)" : "续写（Beta）"), "\(shown.map(\.text))")
    }

    @Test(arguments: ["en", "zh"])
    func v6_settingsAISaysNothingOfItWhenAutocompleteIsOffOrStaysOnThisMac(language: String) throws {
        let off = [State(language: language, autocomplete: false)]
            + [Provider.apple, .hosted].flatMap { provider in
                [true, false].map { State(language: language, autocomplete: $0, provider: provider) }
            }
        for state in off {
            let shown = try told(state).ai.map(\.text)
            let title = language == "en" ? "Autocomplete (Beta)" : "续写（Beta）"
            #expect(!shown.isEmpty, "premise: the page's texts are read")
            #expect(!shown.contains(title) && !shown.contains(state.switchText), "\(state): \(shown)")
        }
    }
}
