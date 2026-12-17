import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
#if canImport(AppKit)
import AppKit
#endif

// Acceptance tests for the last UI fixes before 0.7.8 (aio-notes/fixafter078/SPEC.md), written from the spec by a
// separate agent (AGENTS.md rules 11, 20), against the panel models the presenter makes and the settings document:
//  F3. Settings › Commands: a plugin's description names its commands with the user's trigger ("~days +10", not
//      "@days +10"). Here: the settings document's item for an installed plugin (`plugins.installed`, its `detail`),
//      the text every platform's Settings shows for it. (That the Mac's row shows the whole text, wrapped, never cut
//      with "…", is the SwiftUI row's: checked on screen.)
//  F4. Esc in every panel footer where Esc does something: the typed question (Ask AI's rows: "⌥+number pick" only),
//      the one @ list ("→ back to the app", "⌥+number pick"), `@reply`'s answers ("⏎", "⌘R") and clipboard history
//      (⏎, "← →") show Esc too, with the words the footer's own text gives Esc there (the same words as the existing
//      Esc hints: "clear", "cancel", "as typed", "back", "hides"). Read as the Mac draws the footer: `footerHints`.
//  F6. A screen reader hears "Answering…" once while an answer is awaited: of all the panel's accessibility elements
//      (`PanelAccessibility.children`: the rows, the status, the footer), the waiting word is in one only.
struct FixAfter078PanelTextTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let controlV = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control)

    static let languages = ["en", "zh-Hans"]

    func presenter(_ language: String) -> PanelPresenter { PanelPresenter(config: .default, language: language, terms: .mac) }

    func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    // MARK: - F4. Esc in the footer

    /// What the footer's text says Esc does: the words after "Esc" in the part of the footer that names it ("Esc clear":
    /// "clear"; "→ or Esc hides": "hides"; "Esc 清除": "清除"). Nil: the footer doesn't name Esc.
    static func escWords(_ footer: String) -> String? {
        for part in footer.components(separatedBy: " · ") {
            let words = part.split(separator: " ", omittingEmptySubsequences: true)
            guard let esc = words.firstIndex(of: "Esc") else { continue }
            let rest = words[words.index(after: esc)...].joined(separator: " ")
            return rest.isEmpty ? nil : rest
        }
        return nil
    }

    /// The panel's footer as the Mac draws it (keycaps and words): an Esc keycap with the words the footer's text gives
    /// Esc there. `place` names the panel in the message.
    static func expectEsc(_ model: PanelModel, _ place: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let drawn = model.footerHints.hints
        let shown = drawn.map { "\($0.key) \($0.text)" }
        let esc = drawn.first { $0.key == "Esc" }
        #expect(esc != nil, "\(place): no Esc in the footer drawn: \(shown); footer text \"\(model.footer)\"",
                sourceLocation: sourceLocation)
        guard let esc else { return }
        #expect(!esc.text.isEmpty, "\(place): Esc without words: \(shown)", sourceLocation: sourceLocation)
        if let said = escWords(model.footer) {
            #expect(esc.text == said, "\(place): Esc drawn as \"\(esc.text)\", the footer's text says \"Esc \(said)\"",
                    sourceLocation: sourceLocation)
        }
    }

    /// The typed question: "@question " and a question, Ask AI's two rows offered (the window in front may go with it),
    /// so the footer drawn was "⌥+number pick" only. Esc clears what was typed there, as the footer's text says.
    @Test(arguments: Self.languages)
    func f4_theTypedQuestionShowsEsc(language: String) throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        c.readsFrontContext = { true }
        _ = c.handleKeyDown(at)
        _ = type("question", c)
        _ = c.handleKeyDown(tab)
        _ = type("move the meeting", c)
        try #require(!c.questionAskRows.isEmpty, "the premise: Ask AI's rows offered: \(c.draft)")
        let model = presenter(language).model(for: c)
        try #require(model.footerHints.hints.contains { $0.text == presenter(language).pickByNumber || $0.key.contains("⌥") },
                     "the premise: the typed question's panel: \(model.footerHints.hints)")
        Self.expectEsc(model, "the typed question (\(language))")
    }

    /// The one @ list: the magic key alone, and with text typed. The footer drawn was "→ back to the app" and "⌥+number
    /// pick"; Esc gives the magic key up (alone) or puts the text in as typed, as the footer's text says.
    @Test(arguments: Self.languages)
    func f4_theOneAtListShowsEsc(language: String) throws {
        for typed in ["", "hello there"] {
            let c = Composer(engine: FakeEngine(), actionKey: .enter)
            c.setInputMode(.english)
            c.commands = Command.builtins
            _ = c.handleKeyDown(at)
            _ = type(typed, c)
            try #require(!c.oneAtRows.isEmpty, "the premise: the @ list has rows for \"@\(typed)\"")
            let model = presenter(language).model(for: c)
            try #require(model.footerHints.hints.contains { $0.key == "→" }, "the premise: \"@\(typed)\": \(model.footerHints.hints)")
            Self.expectEsc(model, "the @ list, \"@\(typed)\" (\(language))")
        }
    }

    /// `@reply` with a message pasted, asked: the panel while it is answered, and its three replies in. The replies'
    /// footer drawn was "⏎ insert" and "⌘R three more"; Esc goes back, as the footer's text says.
    @Test(arguments: Self.languages)
    func f4_replysAnswersShowEsc(language: String) throws {
        let (c, _, start) = try Self.replyWaiting(at: at, tab: tab, controlV: controlV)
        _ = c.receive(ConversionResult(versions: ["Sure, see you Saturday.", "Sorry, I can't make it.", "Let me check."]
            .map { CandidateLine($0) }), isFinal: true, id: start)
        try #require(c.phase == .choosing && c.offersMoreReplies, "the premise: the three replies, ⌘R for more")
        let model = presenter(language).model(for: c)
        try #require(model.footerHints.hints.contains { $0.key == "⌘R" }, "the premise: \(model.footerHints.hints)")
        Self.expectEsc(model, "@reply's answers (\(language))")
    }

    /// "@reply ", a message pasted with ⌃V, ⏎: the composer while the replies are awaited, the panel then (English), and
    /// the request's id.
    static func replyWaiting(at: KeyEvent, tab: KeyEvent, controlV: KeyEvent) throws -> (Composer, PanelModel, Int) {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.commands = Command.catalog([])
        c.inputLanguages = [.chinese, .english]
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        for ch in "reply" { _ = c.handleKeyDown(k(String(ch))) }
        _ = c.handleKeyDown(tab)
        let asked = c.handleKeyDown(controlV).effects
        let clipboard = try #require(asked.lazy.compactMap { if case let .readClipboard(id) = $0 { id } else { nil } }.first,
                                     "⌃V asked for no clipboard: \(asked)")
        _ = c.pasted(.text("Can you come in on Saturday?"), id: clipboard)
        let started = c.handleKeyDown(enterKey).effects
        let id = try #require(started.lazy.compactMap { if case let .startCommand(command, _, id) = $0, command == .reply { id } else { nil } }
            .first, "@reply wasn't asked: \(started)")
        return (c, PanelPresenter(config: .default, language: "en", terms: .mac).model(for: c), id)
    }

    /// Clipboard history (⌃V) with more rows than a page: the footer drawn was "⏎ inserts" and "← → page"; Esc hides it,
    /// as the footer's text says.
    @Test(arguments: Self.languages)
    func f4_clipboardHistoryShowsEsc(language: String) async throws {
        try await withInterfaceLanguage(language) {
            let services = SessionServices(loadSettings: { .default })
            let composer = Composer()
            composer.setInputMode(.english)
            let host = FakeHost(services: services, composer: composer)
            host.clipboard = .text("item 0")
            host.clipboardHistoryState = .recording
            host.clipboardNow = Date(timeIntervalSince1970: 1_000_000)
            host.clipboardHistory = (1...8).map { index in
                ClipboardHistoryItem(text: "item \(index)", copiedAt: host.clipboardNow.addingTimeInterval(-Double(index) * 60))
            }
            host.keepClipboardHistory()
            host.focus()
            #expect(host.press(FakeHost.controlV))
            let model = try #require(host.panel, "the premise: the clipboard history shows")
            try #require(model.rows.count == ListPage.size && model.footerHints.hints.contains { $0.key == "← →" },
                         "the premise: a page of the rows, ← → turns it: \(model.footerHints.hints)")
            Self.expectEsc(model, "clipboard history (\(language))")
        }
    }

    // MARK: - F6. "Answering…" said once

    #if canImport(AppKit)
    /// What VoiceOver finds in the panel for `model`: each element's label (a row each, the status, the footer).
    @MainActor
    static func spokenElements(_ model: PanelModel) -> [String] {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 400))
        let accessibility = PanelAccessibility(view: view)
        let children = accessibility.children(model, rowFrame: { NSRect(x: 0, y: CGFloat($0) * 30, width: 500, height: 28) },
                                              statusFrame: NSRect(x: 0, y: 300, width: 500, height: 20),
                                              footerFrame: NSRect(x: 0, y: 340, width: 500, height: 20))
        return children.compactMap { ($0 as? NSAccessibilityElement)?.accessibilityLabel() }
    }

    static func occurrences(of word: String, in texts: [String]) -> Int {
        texts.reduce(0) { $0 + $1.components(separatedBy: word).count - 1 }
    }

    /// An @question asked, its answer not in yet: the status says "Answering…"; the footer's accessibility text no longer
    /// says it again ("Answering… · type the next question meanwhile · Esc close" was read after it).
    @MainActor
    @Test func f6_aQuestionAwaitedSaysAnsweringOnce() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        _ = type("question", c)
        _ = c.handleKeyDown(tab)
        _ = type("reply to bob", c)
        _ = c.handleKeyDown(enterKey)
        try #require(c.isQuestionChat, "the premise: the conversation is up")
        let model = presenter("en").model(for: c)
        try #require(model.status == .loading("Answering…"), "the premise: the answer awaited: \(model.status)")
        let said = Self.spokenElements(model)
        #expect(Self.occurrences(of: "Answering…", in: said) == 1, "VoiceOver's elements: \(said)")
        // Said once, not left out: the announcement is the status's word.
        #expect(PanelAccessibility.spoken(model) == "Answering…")
    }

    /// `@reply` asked, its replies not in yet: the status says the waiting word; no other element says it again.
    @MainActor
    @Test func f6_aReplyAwaitedSaysTheWaitingWordOnce() throws {
        let (_, model, _) = try Self.replyWaiting(at: at, tab: tab, controlV: controlV)
        guard case let .loading(word) = model.status else {
            Issue.record("the premise: the replies awaited: \(model.status)")
            return
        }
        try #require(word == "Answering…", "the premise: \(word)")
        let said = Self.spokenElements(model)
        #expect(Self.occurrences(of: word, in: said) == 1, "VoiceOver's elements: \(said)")
    }
    #endif

    // MARK: - F3. A plugin's description with the user's trigger

    /// A plugin whose description names commands with "@" ("@days +10", "@github login"), with the trigger "~": its
    /// item in Settings names them "~days +10", "~github login", in English and in Chinese; with "@" as it is.
    @Test func f3_aPluginsDescriptionUsesTheUsersTrigger() async throws {
        let folder = TestScratch.temporary("fixafter078-plugins-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manifest = #"""
            { "name": "days", "version": "1.0.0", "type": "link", "url": "https://example.com/days?q={input}",
              "summary": { "en": "Dates: @days +10 → Tue, Oct 27 · in 10 days; @github login to search",
                           "zh": "算日期：@days +10 → 周二 10月27日 · 10天后；@github 登录 搜索" } }
            """#
        _ = try #require(try SuggestionsPlugins.install(manifest, in: folder))
        for (trigger, english, chinese) in [("~", "~days +10", "~days +10"), ("@", "@days +10", "@days +10")] {
            let url = folder.appendingPathComponent("config.json")
            try Data(#"{"commandTrigger": "\#(trigger)"}"#.utf8).write(to: url)
            let service = SettingsService(store: SettingsStore(configURL: url), platform: .mac,
                                          library: PluginLibrary(directory: folder.appendingPathComponent("plugins", isDirectory: true)),
                                          secrets: .inMemory())
            for (language, named) in [("en", english), ("zh-Hans", chinese)] {
                let detail = try await withInterfaceLanguage(language) {
                    try #require(service.document().field("plugins.installed")?.items?.first { $0.id == "days" }?.detail,
                                 "the premise: the plugin listed")
                }
                #expect(detail.contains(named), "\(trigger), \(language): \(detail)")
                if trigger != "@" {
                    #expect(!detail.contains("@"), "\(trigger), \(language): a command named with \"@\": \(detail)")
                    #expect(detail.contains(trigger + "github"), "\(trigger), \(language): \(detail)")
                }
            }
        }
    }
}
