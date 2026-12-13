import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Reproductions for the 0.7.8 crash audit's items in the core (audit A), written from the audit's text by the
// independent test author (AGENTS.md rules 11 and 20):
//  C1. An AI result inserted after a selection: `SessionText.afterSelection` compares by Unicode canonical equivalence
//      but cuts by the selection's UTF-16 length, so a selection and a result in different normalization forms (Finder's
//      NFD names, a Hangul word decomposed into jamo) are cut in the wrong place, inside a character, or past the end
//      (NSRangeException).
//  C2. Numbers a script extension or a suggestions source gives, used without limits: a list's `rerun` (seconds) and a
//      script's `queryDelay` (milliseconds) turned into nanoseconds as a UInt64, a list's `fetchedAt` turned into the age
//      the footer says as an Int.
//  H1/H2. Numbers in config.json, used unclamped: `timeoutSeconds` (Settings' field as an Int, the on-device model's
//      watchdog as a Duration) and `maxTokens` (the Claude and Gemini requests add room for thinking to it).
//
// A trap ends the process where it happens, so each crash runs in a child process (Swift Testing's exit test): the test
// fails with the child's crash instead of taking the test run down, and passes once the child exits cleanly. The
// controls (ordinary values) run in the test process and pass today.

struct Audit078ACoreCrashTests {
    // MARK: - C1. A result after a selection in another normalization form

    /// C1. A selection in NFD (Finder's file names: Hangul as jamo, "è" as e + U+0300) longer in UTF-16 than the result
    /// in NFC that begins with the same characters: the result doesn't begin with the selection's code units, so it
    /// replaces the selection (nil), never a trap. (Fails today: the child dies of an uncaught NSRangeException, the rest
    /// cut from past the result's end.)
    @Test(arguments: zip(["한국", "crème brûlée"], ["한국어", "crème brûlée!"]))
    func aDecomposedSelectionLongerThanTheComposedResultIsReplaced(_ selection: String, _ result: String) async throws {
        // The premise: the same characters, the selection the longer in UTF-16.
        let (nfd, nfc) = (selection.decomposedStringWithCanonicalMapping, result.precomposedStringWithCanonicalMapping)
        try #require(nfc.hasPrefix(nfd) && nfd.utf16.count > nfc.utf16.count)
        await #expect(processExitsWith: .success, "inserting \(result) (NFC) after the selection \(selection) (NFD)") {
            [selection, result] in
            let selected = selection.decomposedStringWithCanonicalMapping
            let answer = result.precomposedStringWithCanonicalMapping
            let length = selected.utf16.count
            let rest = SessionText.afterSelection(answer, Composer.Selection(text: selected, range: 10..<10 + length))
            exit(rest == nil ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// C1, the forms the other way round or not as long: never a cut inside a character or one off, the whole result in
    /// the selection's place (nil). (Fails today: "café" in NFD after "café" in NFC leaves "\u{301} au lait", a lone
    /// accent; "café" in NFC after it in NFD leaves "au lait", its space lost; Hangul in NFD after the NFC word leaves
    /// jamo.)
    @Test func aSelectionInAnotherNormalizationFormIsReplacedNotCut() {
        let (cafeNFC, cafeNFD) = ("caf\u{E9}", "cafe\u{301}")
        #expect(SessionText.afterSelection(cafeNFD + " au lait", Composer.Selection(text: cafeNFC, range: 3..<7)) == nil,
                "NFC selection, NFD result")
        #expect(SessionText.afterSelection(cafeNFC + " au lait", Composer.Selection(text: cafeNFD, range: 3..<8)) == nil,
                "NFD selection, NFC result")
        let hangul = "한국어".decomposedStringWithCanonicalMapping
        #expect(SessionText.afterSelection(hangul, Composer.Selection(text: "한국", range: 0..<2)) == nil,
                "NFC Hangul selection, NFD result")
    }

    /// The control (passes today): a result that begins with the selection's very code units, in either form, has the
    /// rest go in at the selection's end; one that begins with the selection's units only part way into a character
    /// (an accent or a skin tone after it) isn't cut there.
    @Test func theSameCodeUnitsStillGoInAfterTheSelection() {
        let cafeNFD = "cafe\u{301}"
        #expect(SessionText.afterSelection(cafeNFD + " au lait", Composer.Selection(text: cafeNFD, range: 3..<8))
            .map { [$0.text, String($0.at)] } == [" au lait", "8"])
        let hangul = "한국".decomposedStringWithCanonicalMapping
        #expect(SessionText.afterSelection(hangul + " 사람", Composer.Selection(text: hangul, range: 0..<6))
            .map { [$0.text, String($0.at)] } == [" 사람", "6"])
        #expect(SessionText.afterSelection("你好👋 再见", Composer.Selection(text: "你好👋", range: 0..<4))
            .map { [$0.text, String($0.at)] } == [" 再见", "4"])
        #expect(SessionText.afterSelection("e\u{301}tude", Composer.Selection(text: "e", range: 0..<1)) == nil)
        #expect(SessionText.afterSelection("👍🏽 ok", Composer.Selection(text: "👍", range: 0..<2)) == nil)
    }

    // MARK: - C2a, C2b. A script extension's list

    /// A focused text field's session in English that offers `folder`'s script extensions.
    static func listHost(_ folder: ScriptFolder) -> FakeHost {
        var services = SessionServices(loadSettings: { .default })
        services.levelOne = { .engine(FakeEngine()) }
        let index = folder.load()
        services.loadExtensions = { _, _ in index }
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        return host
    }

    /// C2a. A `list` command whose Script Filter JSON asks to run again after more seconds than a UInt64 of nanoseconds
    /// holds: its rows show and stay, the session after them goes on without a trap. (Fails today: the child dies once
    /// the rows are posted, `UInt64(rerun * 1_000_000_000)` in `SessionTasks.runList`.)
    @Test(arguments: ["1e300", "1e20"])
    func aListsRerunNoUInt64HoldsShowsItsRows(_ rerun: String) async {
        await #expect(processExitsWith: .success, "a list that says \"rerun\": \(rerun)") { [rerun] in
            let folder = ScriptFolder()
            folder.add("farlist.sh", script(["output list", "input optional"],
                                            #"echo '{"items": [{"title": "Row one"}, {"title": "Row two"}], "rerun": \#(rerun)}'"#))
            let host = Self.listHost(folder)
            host.type("@farlist")
            host.press(FakeHost.tab)
            guard host.settle(timeout: 15, until: { host.composer.currentList?.items.map(\.title) == ["Row one", "Row two"] }) else {
                exit(EXIT_FAILURE)
            }
            // The session's work after the rows (its wait before the next run) has its moment.
            host.settle(timeout: 0.5) { false }
            exit(host.panel?.rows.isEmpty == false ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The script of `aHugeQueryDelay…`: a list, its text optional, run again no sooner than 1e30 ms after a key.
    static let slowList = script(["output list", "input optional", "queryDelay 1e30"],
                                 #"echo '{"items": [{"title": "Row one"}, {"title": "Row two"}]}'"#)

    /// C2b. A script extension whose `queryDelay` is 1e30 ms: the first run, once the command is picked, shows its rows;
    /// a key typed into the list then waits that long before the next run, and the rows shown stay up meanwhile, without
    /// a trap. (Fails today: the child dies on the key, `UInt64(delay * 1_000_000_000)` in `SessionTasks.asTyped`.)
    @Test func aHugeQueryDelayDoesNotCrashOnTheNextKey() async {
        await #expect(processExitsWith: .success, "typing into a list whose queryDelay is 1e30 ms") {
            let folder = ScriptFolder()
            folder.add("slowlist.sh", Self.slowList)
            let host = Self.listHost(folder)
            host.type("@slowlist")
            host.press(FakeHost.tab)
            guard host.settle(timeout: 15, until: { host.composer.currentList?.items.isEmpty == false }) else { exit(EXIT_FAILURE) }
            host.type("x")
            host.settle(timeout: 0.5) { false }
            exit(host.panel?.rows.isEmpty == false ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The control (passes today): such a script loads as before, a non-negative `queryDelay` accepted.
    @Test func aHugeQueryDelayStillLoads() {
        let folder = ScriptFolder()
        folder.add("slowlist.sh", Self.slowList)
        let index = folder.load()
        #expect(index.commands.map(\.name) == ["slowlist"], "skipped: \(index.skipped)")
    }

    // MARK: - H1a, H2b. Numbers in config.json

    /// A config.json of `json` in a folder of its own (removed when the test process exits).
    static func configFile(_ json: String) throws -> URL {
        let folder = TestScratch.temporary("audit078a-config-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    /// Settings as the app makes them from the file at `url`, on the Mac.
    static func settings(_ url: URL) -> SettingsService {
        SettingsService(store: SettingsStore(configURL: url), platform: .mac,
                        library: PluginLibrary(directory: url.deletingLastPathComponent().appendingPathComponent("plugins", isDirectory: true)))
    }

    /// H1a. A config.json whose `timeoutSeconds` no Int holds: Settings → Model Settings still lists its timeout field,
    /// without a trap (its value as the implementer sees fit). (Fails today: the child dies building the document,
    /// `Int(config.timeoutSeconds)` in `SettingsSchema.request`.)
    @Test(arguments: ["1e300", "-1e300"])
    func settingsShowATimeoutNoIntHolds(_ timeout: String) async {
        await #expect(processExitsWith: .success, "Settings with \"timeoutSeconds\": \(timeout)") { [timeout] in
            let url = try Self.configFile(#"{"uiLanguage": "en", "timeoutSeconds": \#(timeout)}"#)
            let request = Self.settings(url).document().sections.first { $0.id == "request" }
            exit(request?.fields.contains { $0.id == "timeoutSeconds" } == true ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// H1a, the on-device model: with such a `timeoutSeconds`, a request to it is asked without a trap while its answer
    /// is on its way. (Fails today: the child dies in the model's watchdog, `.seconds(timeout)` in `AppleModel.stream`.)
    @Test(arguments: ["1e300", "-1e300"])
    func theOnDeviceModelTakesATimeoutNoDurationHolds(_ timeout: String) async {
        await #expect(processExitsWith: .success, "the on-device model with \"timeoutSeconds\": \(timeout)") { [timeout] in
            var config = try Config.load(from: Self.configFile(#"{"provider": "apple", "timeoutSeconds": \#(timeout)}"#))
            config.setOrder([OutputLanguage.english])
            let fixed = config
            let model = StubAppleModel(answer: ["EN: Hi."], hangs: true)
            let converter = Converter(loadConfig: { fixed }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: model, hasAWSProfile: { _ in false })
            let reading = Task { for try await _ in converter.convert("你好") {} }
            let deadline = Date().addingTimeInterval(10)
            while model.requests.isEmpty, Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
            // The watchdog that started with the request has its first look.
            try await Task.sleep(nanoseconds: 300_000_000)
            reading.cancel()
            exit(model.requests.isEmpty ? EXIT_FAILURE : EXIT_SUCCESS)
        }
    }

    /// H2b. A config.json whose `maxTokens` is `Int.max` or within the thinking's room of it: a Claude API or Gemini
    /// request (effort on, as by default) is built and sent, its output limit a positive number, without a trap. Through
    /// the converter, as a command's request goes; the service is a stub that answers nothing (no network). (Fails today:
    /// the child dies building the request, `maxTokens + thinkingHeadroom` in `HTTPProviders.makeRequest`.)
    @Test(arguments: ["anthropic", "gemini"], ["9223372036854775807", "9223372036854775000"])
    func aMaxTokensNearIntMaxStillBuildsTheRequest(_ provider: String, _ maxTokens: String) async {
        await #expect(processExitsWith: .success, "a \(provider) request with \"maxTokens\": \(maxTokens)") { [provider, maxTokens] in
            let host = "\(provider).audit078a.test"
            let config = try Config.load(from: Self.configFile(
                #"{"provider": "\#(provider)", "\#(provider)": {"baseURL": "https://\#(host)"}, "maxTokens": \#(maxTokens)}"#))
            let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { config },
                                      loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in "sk-test-EXAMPLE" }, loadJargon: { _ in [] }, hasAWSProfile: { _ in false })
            do {
                for try await _ in converter.convert("你好") {}
            } catch {
                // The stub answers nothing: the request was sent, and that's what is looked at.
            }
            guard let body = StubURLProtocol.lastRequest(host: host)?.httpBody,
                  let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { exit(EXIT_FAILURE) }
            let limit = provider == "anthropic" ? json["max_tokens"] : (json["generationConfig"] as? [String: Any])?["maxOutputTokens"]
            exit(((limit as? NSNumber)?.doubleValue ?? 0) > 0 ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The control (passes today): ordinary numbers in the file come through as they are: the config's, Settings' fields,
    /// and the Claude API request's limit with the thinking's room on top.
    @Test func ordinaryNumbersInTheFileComeThroughUnchanged() throws {
        let url = try Self.configFile(#"{"uiLanguage": "en", "provider": "anthropic", "timeoutSeconds": 30, "maxTokens": 4000}"#)
        let config = try Config.load(from: url)
        #expect(config.timeoutSeconds == 30 && config.maxTokens == 4000)
        let request = try #require(Self.settings(url).document().sections.first { $0.id == "request" })
        #expect(request.fields.first { $0.id == "timeoutSeconds" }?.value == .number(30))
        #expect(request.fields.first { $0.id == "maxTokens" }?.value == .number(4000))
        let body = ConverseRequest(system: [.init("You are the writing assistant.")], messages: [.init(role: "user", text: "你好")],
                                   inferenceConfig: .init(maxTokens: nil, temperature: nil))
        let http = try HTTPProviders.makeRequest(body, provider: .anthropic, settings: config.settings(for: .anthropic), key: "sk-test-EXAMPLE",
                                                 maxTokens: body.inferenceConfig.maxTokens ?? config.maxTokens, timeout: config.timeoutSeconds)
        let httpBody = try #require(http.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: httpBody) as? [String: Any])
        #expect(json["max_tokens"] as? Int == 4000 + HTTPProviders.thinkingHeadroom)
    }
}

// MARK: - C2c. A suggestions list's age

extension Audit078ACoreCrashTests {
    /// The suggestions rig's tests take turns (`SuggestionsOneAtATime`): the control here waits for its session's work.
    @Suite(.serialized, SuggestionsOneAtATime())
    struct SuggestionsListAge {
        static let allRows = ["#7001", "#7002", "#7090", "#7100", "#789"]

        /// C2c. A source's list whose `fetchedAt` (its load's output) is absurdly far in the past: its rows show, the footer
        /// with no age or one that holds, without a trap. (Fails today: the child dies making the panel,
        /// `Int(seconds / 60)` in `InputSession.listAge`.)
        @Test func aListMadeAbsurdlyLongAgoShowsItsRows() async {
            await #expect(processExitsWith: .success, "a list whose fetchedAt is -1e30") {
                let world = SuggestionsWorld()
                try world.github(fetchedAt: Date(timeIntervalSince1970: -1e30))
                let field = world.field()
                field.type("#7")
                exit(field.waitForIssues(Self.allRows) ? EXIT_SUCCESS : EXIT_FAILURE)
            }
        }

        /// C2c, the list read from the cache on disk (as the next launch reads it, while the source loads again), its
        /// `fetchedAt` as far in the past. (Fails today as above.)
        @Test func aCachedListMadeAbsurdlyLongAgoShowsItsRows() async {
            await #expect(processExitsWith: .success, "a cached list whose fetchedAt is -1e30") {
                let world = SuggestionsWorld()
                let cache = world.folder.appendingPathComponent("cache", isDirectory: true)
                world.cacheFolder = cache
                try world.github()
                world.runtime.holdLoads = true
                let cached = SuggestionsStore.CachedList(items: SuggestionsItems.issues, fetchedAt: -1e30,
                                                         loadedAt: world.clock.now.timeIntervalSince1970 - 60, lastUsed: nil)
                try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
                let file = cache.appendingPathComponent(CompletionSourceKey(plugin: "github", source: "issues").fileName)
                try JSONEncoder().encode(cached).write(to: file)
                let field = world.field()
                field.type("#7")
                exit(field.waitForIssues(Self.allRows) ? EXIT_SUCCESS : EXIT_FAILURE)
            }
        }

        /// The control (passes today): an ordinary age keeps its words, 12 minutes "12 min ago".
        @Test func anOrdinaryAgeIsStillSaid() async throws {
            try await withInterfaceLanguage("en") {
                let world = SuggestionsWorld()
                try world.github(fetchedAt: world.clock.now.addingTimeInterval(-(12 * 60 + 5)))
                let field = world.field()
                field.type("#7")
                #expect(field.waitForIssues(Self.allRows), "\(field.issuesShown)")
                #expect(field.footer.contains("12 min ago"), "\(field.footer)")
            }
        }
    }
}
