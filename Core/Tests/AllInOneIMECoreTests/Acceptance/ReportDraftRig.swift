import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The rig for the acceptance tests of the auto-drafted issue report (0.7.8, `@reportissue`; ReportDraft*AcceptanceTests).
// A real `InputSession` in a fake field (`FakeHost`), a stand-in pinyin engine (`FakeEngine`: "nihao" gives 你好 / 拟好),
// the session's clock moved by the test, and the user's own AI provider (the Claude API at a test host of its own),
// served by `StubURLProtocol`: every request it gets is kept, nothing leaves the Mac, nothing is paid for.

/// The session's clock (`SessionServices.uptime`), moved by the test.
final class ReportDraftClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: TimeInterval = 5000
    var now: TimeInterval { lock.withLock { value } }
    func advance(_ seconds: TimeInterval) { lock.withLock { value += seconds } }
}

/// What the AI answers a request: a text (streamed in two parts), an HTTP error, or no answer at all (the connection
/// fails).
enum ReportDraftAnswer {
    case draft(String)
    case httpError(Int)
    case unanswered
}

struct ReportDraftRig {
    let host: FakeHost
    let engine: FakeEngine
    let clock: ReportDraftClock
    /// The AI provider's host (the user's own: `Config.anthropic.baseURL`).
    let providerHost: String
    let config: Config

    /// The app the field is in.
    static let app = "com.example.notes"
    /// A plain draft, as the AI is asked to write it.
    static let draft = """
        Title: Candidates disappear after picking one

        ### What happened

        The candidate panel closed after a candidate was picked.

        ### Steps to reproduce

        1. Type pinyin
        2. Pick the first candidate

        ### What you expected

        The panel should stay usable.
        """

    /// A field of `app` with Chinese and English, the Claude API as the AI provider at a host of the test's own (which
    /// answers `answer`), the session's diagnostics read from the settings as the Mac's shell reads them; `change` made to
    /// the settings; `problems` the recent problems' lines; `screenshot` what the shell can take.
    init(_ name: String = #function, app: String? = ReportDraftRig.app, answer: ReportDraftAnswer = .draft(ReportDraftRig.draft),
         problems: [String] = [], screenshot: ReportScreenshot = .none, english: Bool = true, uiLanguage: String = "en",
         change: (inout Config) -> Void = { _ in }) {
        self.init(name, app: app, answers: [answer], problems: problems, screenshot: screenshot, english: english,
                  uiLanguage: uiLanguage, change: change)
    }

    /// The same, the AI answering each request in turn with the next of `answers` (the last one again after them).
    init(_ name: String = #function, app: String? = ReportDraftRig.app, answers: [ReportDraftAnswer],
         problems: [String] = [], screenshot: ReportScreenshot = .none, english: Bool = true, uiLanguage: String = "en",
         change: (inout Config) -> Void = { _ in }) {
        providerHost = "report-draft-\(UUID().uuidString.prefix(8).lowercased()).test"
        if answers.contains(where: { if case .unanswered = $0 { true } else { false } }) {
            StubURLProtocol.register(host: providerHost, [])
        } else {
            StubURLProtocol.register(host: providerHost, answers.map(Self.response))
        }
        var config = Config.default
        config.uiLanguage = uiLanguage
        config.setOrder([Language.chinese, .english])
        config.provider = .anthropic
        config.anthropic.baseURL = "https://\(providerHost)"
        config.anthropic.model = "claude-haiku-4-5"
        config.redaction = RedactionSettings(enabled: false)
        change(&config)
        let fixed = config
        self.config = fixed
        let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { fixed },
                                  loadCredentials: { _ in throw ProviderError.missingKey(.bedrock) },
                                  loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] }, hasAWSProfile: { _ in false })
        let clock = ReportDraftClock()
        clock.advance(Double(abs(name.hashValue % 1000)))
        self.clock = clock
        var services = SessionServices(converter: converter, loadSettings: { fixed })
        services.uptime = { clock.now }
        services.recentProblems = { problems }
        services.reportScreenshot = { _ in screenshot }
        let engine = FakeEngine()
        self.engine = engine
        services.levelOne = { .engine(engine) }
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.setInputMode(english ? .english : .chinese)
        // The diagnostics as the Mac's shell reads them (`IssueReporting`): from the settings, the input scheme with them.
        composer.issueDiagnostics = {
            IssueReport.Diagnostics(config: fixed, appVersion: "0.7.8", macOS: "26.1", architecture: "arm64",
                                    interfaceLanguage: "en", languagePacks: ["zh-pinyin 1.0.0"], plugins: 0, extensions: 0)
        }
        host = FakeHost(services: services, composer: composer)
        host.app = app
        host.appTypesKeys = true
        host.focus()
        // The field's focus sets the input language the settings start with: the test's, after it.
        composer.setInputMode(english ? .english : .chinese)
    }

    var composer: Composer { host.composer }

    static func response(_ answer: ReportDraftAnswer) -> StubURLProtocol.Response {
        switch answer {
        case let .draft(text):
            return .init(status: 200, headers: ["Content-Type": "text/event-stream"], chunks: [RedactionTests.claudeAnswer(text)])
        case let .httpError(status):
            return .init(status: status, headers: ["Content-Type": "application/json"],
                         chunks: [Data(#"{"type":"error","error":{"type":"api_error","message":"boom"}}"#.utf8)])
        case .unanswered:
            return .init(status: 200, headers: [:], chunks: [])
        }
    }

    // MARK: Typing

    /// Types `text` a key at a second's distance each (the clock moves): letters, digits, punctuation, spaces.
    func type(_ text: String, every seconds: TimeInterval = 0.2) {
        for character in text {
            clock.advance(seconds)
            host.type(String(character))
        }
    }

    func press(_ key: KeyEvent) {
        clock.advance(0.2)
        host.press(key)
    }

    /// `@reportissue` typed with `sentence` after it (none: nothing), then ⏎.
    func report(_ sentence: String = "") {
        clock.advance(1)
        // The trigger opens the commands at the start of the field or of a line ("bob@example.com" is an address): the
        // user starts a new line in the app first.
        if let last = host.document.last, !last.isNewline { host.document += "\n" }
        host.type("@reportissue" + (sentence.isEmpty ? "" : " " + sentence))
        host.press(FakeHost.enter)
    }

    /// Waits for the AI's draft to be in (or given up): the report is to confirm.
    @discardableResult
    func settle(timeout: TimeInterval = 10) -> Bool {
        host.settle(timeout: timeout) {
            if case .translating = composer.phase { return false }
            return true
        }
    }

    /// ⏎ on the report: the page opened.
    func open() { host.press(FakeHost.enter) }

    // MARK: What came out

    /// Every request the provider got.
    var requests: [URLRequest] { StubURLProtocol.requests(host: providerHost) }
    /// Every request's body, as sent.
    var requestBodies: [String] { requests.map { RedactionTests.body($0) } }
    /// Each request's body with JSON's escapes undone (`\n`, `\"`, `\uXXXX`): what the model reads.
    var requestTexts: [String] { requestBodies.map(Self.unescaped) }

    /// Pages opened (`SessionOutput.open`) that are GitHub's new-issue page.
    var issuePages: [String] { host.opened.filter { $0.hasPrefix(IssueReport.newIssueAddress) } }

    /// The opened page's title and body, decoded.
    var openedIssue: (title: String, body: String)? {
        guard let page = issuePages.last, let parts = URLComponents(string: page) else { return nil }
        let items = parts.queryItems ?? []
        return (items.first { $0.name == "title" }?.value ?? "", items.first { $0.name == "body" }?.value ?? "")
    }

    /// The trace's lines as a report would list them now.
    var traceLines: [String] { host.session.services.reportTrace.trace.lines(at: clock.now) }
    /// The trace's entries, oldest first.
    var traceEntries: [ReportTrace.Entry] { host.session.services.reportTrace.trace.entries }

    /// The screenshot steps the shell was asked for, in order.
    var pictureSteps: [ReportPicture] {
        host.platformActions.compactMap { if case let .reportPicture(step) = $0 { step } else { nil } }
    }

    /// Every text a panel model shows: its rows, status, notes, footer, hints … (reflected: whatever it has).
    static func texts(_ model: PanelModel?) -> [String] {
        guard let model else { return [] }
        var found: [String] = []
        func walk(_ value: Any) {
            if let text = value as? String {
                found.append(text)
                return
            }
            for child in Mirror(reflecting: value).children { walk(child.value) }
        }
        walk(model)
        return found
    }

    /// Every panel shown so far, in order.
    var panels: [PanelModel] { host.outputs.compactMap { if case let .panel(model) = $0 { model } else { nil } } }

    /// JSON's escapes undone, for a look at what a request's text says.
    static func unescaped(_ json: String) -> String {
        var text = json.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\/", with: "/").replacingOccurrences(of: "\\t", with: "\t")
        while let range = text.range(of: #"\\u[0-9a-fA-F]{4}"#, options: .regularExpression),
              let scalar = UInt32(text[range].dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init) {
            text.replaceSubrange(range, with: String(Character(scalar)))
        }
        return text
    }
}
