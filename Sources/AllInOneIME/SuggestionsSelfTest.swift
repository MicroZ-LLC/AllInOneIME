import AllInOneIMECore
import AppKit

final class GitHubStandIn: PluginFetcher, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [String] = []
    var requests: [String] { lock.withLock { asked } }
    let listed: [(number: Int, title: String, state: String)]

    init(issues: [(number: Int, title: String, state: String)] = GitHubStandIn.issues) {
        listed = issues
    }

    static let repository = "octo-org/octo-repo"
    static let issues: [(number: Int, title: String, state: String)] = [
        (1234, "Fix login on the settings page", "open"), (1201, "Panel flickers on a second screen", "closed"),
        (12, "Candidate panel position", "open"), (7, "Docs: how to write a plugin", "open"),
        (17, "Return sends the message", "open"),
    ]

    static func issue(_ number: Int, _ title: String, _ state: String) -> [String: Any] {
        [
            "number": number, "title": title, "state": state, "updated_at": "2026-10-20T08:00:00Z",
            "html_url": "https://github.com/\(repository)/issues/\(number)",
        ]
    }

    func fetch(_ requests: [PluginRequest]) -> [PluginResponse] {
        lock.withLock { asked += requests.map(\.url) }
        return requests.map { request in
            let base = "https://api.github.com/repos/\(Self.repository)/issues"
            func json(_ value: Any) -> PluginResponse {
                PluginResponse(
                    status: 200, text: String(decoding: (try? JSONSerialization.data(withJSONObject: value)) ?? Data(), as: UTF8.self))
            }
            if request.url.hasPrefix(base + "?") { return json(listed.map { Self.issue($0.number, $0.title, $0.state) }) }
            if request.url.hasPrefix(base + "/"), let number = Int(request.url.dropFirst(base.count + 1)) {
                guard let found = listed.first(where: { $0.number == number }) else { return PluginResponse(status: 404, text: "{}") }
                return json(Self.issue(found.number, found.title, found.state))
            }
            return PluginResponse(error: "not allowed: \(URL(string: request.url)?.host ?? request.url)")
        }
    }
}

extension SelfTest {
    @MainActor
    static func isolateSuggestions(in directory: URL) {
        SuggestionsShared.store = SuggestionsStore()
        SuggestionsShared.cacheFolder = directory.appendingPathComponent("suggestions-cache", isDirectory: true)
        SuggestionsShared.packs = CodingPackStore(directory: directory.appendingPathComponent("coding-packs", isDirectory: true))
        SuggestionsShared.runtime = PluginCompletionRuntime(mode: .inProcess(fetcher: { _ in GitHubStandIn() }))
        CodingPackManager.shared.library = CodingPackLibrary(store: SuggestionsShared.packs)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("suggestions-cache"))
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("coding-packs"))
    }

    static func useGitHubPlugin(
        _ controller: AllInOneIMEInputController, in folder: URL,
        issues listed: [(number: Int, title: String, state: String)] = GitHubStandIn.issues
    ) -> CompletionSourceApproval? {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let source = coreFile("Plugins/github", for: "the GitHub plugin from the core's Plugins/github") else { return nil }
        guard (try? FileManager.default.copyItem(at: source, to: folder.appendingPathComponent("github"))) != nil,
            let github = PluginStore.load(from: folder).plugins.first(where: { $0.name == "github" }),
            let issues = github.manifest.completions.first, let approval = CompletionSourceApproval(enabling: issues, of: github)
        else {
            check(false, "the GitHub plugin from \(source.path), with its issues source")
            return nil
        }
        let standIn = GitHubStandIn(issues: listed)
        var services = controller.services.suggestions
        services.store = SuggestionsStore()
        services.runtime = PluginCompletionRuntime(mode: .inProcess(fetcher: { _ in standIn }))
        services.cacheFolder = nil
        services.settings = { SuggestionsSettings(enabled: [approval]) }
        services.preferences = { _ in ["repos": GitHubStandIn.repository] }
        controller.services.suggestions = services
        controller.services.plugins = { _ in [github] }
        return approval
    }

    static func coreFile(_ path: String, for what: String) -> URL? {
        let (core, named) = coreFolder
        let url = core.appendingPathComponent(path)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        if !named, !FileManager.default.fileExists(atPath: core.path) {
            print(
                "  the core's checkout this build was made from, \(core.path), isn't on this Mac: ALLINONEIME_CORE_DIR=<the core's folder> runs this"
            )
            skip(what, noSourceTree)
        } else {
            check(false, "\(what): no \(url.path)")
        }
        return nil
    }

    static func testSuggestions(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("Suggestions: the GitHub plugin's issues and Code (a stand-in for api.github.com)", needs: .composing)
        let saved = (
            services: controller.services.suggestions, plugins: controller.services.plugins, settings: settings,
            shiftHeld: TranslateModeShared.shiftHeld, pointer: TranslateModeShared.pointer, stickyKeys: TranslateModeShared.stickyKeys
        )
        let folder = snapshotDirectory.appendingPathComponent("suggestions-plugins", isDirectory: true)
        defer {
            (controller.services.suggestions, controller.services.plugins, settings) = (saved.services, saved.plugins, saved.settings)
            (TranslateModeShared.shiftHeld, TranslateModeShared.pointer, TranslateModeShared.stickyKeys) = (
                saved.shiftHeld, saved.pointer, saved.stickyKeys
            )
            try? FileManager.default.removeItem(at: folder)
            controller.commitComposition(client)
            client.bundleIDOverride = nil
            controller.activateServer(client)
            controller.composer.setInputMode(settings.defaultInput)
            client.inserted.removeAll()
            if let notice = controller.notice { controller.endNotice(notice) }
        }
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let source = coreFile("Plugins/github", for: "the GitHub plugin from the core's Plugins/github") else { return }
        guard (try? FileManager.default.copyItem(at: source, to: folder.appendingPathComponent("github"))) != nil,
            let github = PluginStore.load(from: folder).plugins.first(where: { $0.name == "github" }),
            let issues = github.manifest.completions.first
        else {
            return check(false, "the GitHub plugin from \(source.path), with its issues source")
        }
        check(
            issues.prefix == "#" && issues.list && issues.query && issues.queryMinChars == 2 && github.manifest.preferences.count == 2,
            "the core's Plugins/github: #, a list and a query from 2 characters, two preferences (\(github.manifest.completions.count) source)"
        )
        let standIn = GitHubStandIn()
        var services = saved.services
        services.store = SuggestionsStore()
        services.runtime = PluginCompletionRuntime(mode: .inProcess(fetcher: { _ in standIn }))
        services.cacheFolder = nil
        let approval = CompletionSourceApproval(enabling: issues, of: github)
        services.settings = { SuggestionsSettings(enabled: approval.map { [$0] } ?? []) }
        services.preferences = { _ in ["repos": GitHubStandIn.repository] }
        controller.services.suggestions = services
        controller.services.plugins = { _ in [github] }
        settings.setOrder([Language.chinese, .english])
        controller.commitComposition(client)
        client.bundleIDOverride = "com.example.editor"
        controller.activateServer(client)
        controller.composer.setInputMode(.english)
        client.inserted.removeAll()

        type("#", controller, client)
        let one = event("1", code: keyCodes["1"] ?? 0)
        let first = controller.handle(one, client: client)
        let again = controller.handle(one, client: client)
        let listed = pump(timeout: 5) { controller.session.panelModel().rows.contains { $0.text.hasPrefix("#1234") } }
        let rows = controller.session.panelModel().rows.map(\.text)
        check(
            listed && !standIn.requests.contains { $0.hasSuffix("/issues/1") },
            "\"#1\": the plugin's list as rows (\(rows)), no query yet: \(standIn.requests.count) request(s)")
        type("2", controller, client)
        let queried = pump(timeout: 5) { standIn.requests.contains { $0.hasSuffix("/issues/12") } }
        let model = controller.session.panelModel()
        check(
            queried
                && model.rows.map(\.text).prefix(3) == [
                    "#1234 Fix login on the settings page", "#1201 Panel flickers on a second screen", "#12 Candidate panel position",
                ]
                && (model.footer + " " + (model.detail ?? "")).contains("GitHub"),
            "\"#12\": its rows (\(model.rows.map(\.text))), the query asked once 2 characters follow #, the footer naming the source")
        check(
            again == first && !standIn.requests.contains { $0.hasSuffix("/issues/112") },
            "\"1\" handed over twice (the same key down): the copy answered as the first (\(again)) and dropped, the token \"#12\" (\(standIn.requests.count) request(s))"
        )
        snapshot("suggestions-rows", in: snapshotDirectory)
        check(
            CandidatePanel.shared.isShowing && CandidatePanel.shared.view.model.rows.count == model.rows.count,
            "…drawn in the candidate panel")
        let enter = Platform.current.terms.enter
        let footer = tr("Tab 或 \(enter) 上屏 · ↑↓ 选择 · → 或 Esc 关闭", "Tab or \(enter) insert · ↑↓ choose · → or Esc close")
        check(
            model.highlighted == 0 && model.footer == footer,
            "…the first row chosen, drawn selected from the start (decision 31: \(String(describing: model.highlighted))), the footer \"\(model.footer)\""
        )
        check(
            press(controller, client, "\t", code: VirtualKey.tab) && client.inserted.last == "34 Fix login on the settings page",
            "Tab inserts what wasn't typed of the first row, with its title: \"\(client.inserted.last ?? "")\"")
        check(controller.session.panelModel().rows.isEmpty, "…and the rows go")
        check(!press(controller, client, "\t", code: VirtualKey.tab), "…no rows: Tab is the app's")

        controller.commitComposition(client)
        client.bundleIDOverride = "com.tinyspeck.slackmacgap"
        controller.activateServer(client)
        controller.composer.setInputMode(.english)
        type("#12", controller, client)
        let slackRows = pump(timeout: 5) { !controller.session.panelModel().rows.isEmpty }
        check(
            slackRows && press(controller, client, "\r", code: VirtualKey.returnKey)
                && client.inserted.last == "34 Fix login on the settings page https://github.com/\(GitHubStandIn.repository)/issues/1234",
            "Slack: Return inserts \"{arg} {title} {url}\" of the chosen row: \"\(client.inserted.last ?? "")\"")
        _ = space(controller, client)
        client.inserted.removeAll()
        type("#12", controller, client)
        let slackAgain = pump(timeout: 5) { !controller.session.panelModel().rows.isEmpty }
        let hidden = press(controller, client, "", code: VirtualKey.right) && controller.session.panelModel().rows.isEmpty
        check(
            slackAgain && hidden && !press(controller, client, "\r", code: VirtualKey.returnKey) && client.inserted.isEmpty,
            "…→ hides the rows, then Return is Slack's: \"#12\" sent as typed (\(client.inserted))")

        let local = folder.appendingPathComponent("accounts", isDirectory: true)
        try? FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        try? Data(
            #"""
            { "name": "accounts", "version": "1.0.0", "type": "script", "script": "main.js", "hosts": [],
              "completions": [ { "name": "ids", "title": "Accounts", "compare": "exact", "list": true } ] }
            """#.utf8
        ).write(to: local.appendingPathComponent("plugin.json"))
        try? Data(#"function load(ctx) { return { items: [ { match: "123456789012", title: ctx.language + " " + ctx.source } ] }; }"#.utf8)
            .write(to: local.appendingPathComponent("main.js"))
        if let plugin = PluginStore.load(from: folder).plugins.first(where: { $0.name == "accounts" }),
            let ids = plugin.manifest.completions.first
        {
            let call = CompletionCall(
                plugin: plugin, source: ids, context: CompletionContext(source: "ids", preferences: [:], language: .english),
                timeout: 10, scriptSHA256: plugin.scriptURL.flatMap(PluginStore.sha256(of:)))
            let output = runAsync(15) { try? await PluginCompletionRuntime().load(call) } ?? nil
            let list = output.flatMap { try? CompletionOutput.read($0).get() }
            check(
                list?.items.first?.match == "123456789012" && list?.items.first?.title == "en ids",
                "a completion script's load in its child process (--run-plugin … --completion load): \(output.map { String(decoding: $0, as: UTF8.self) } ?? "nothing")"
            )
        } else {
            check(false, "the local accounts plugin loads")
        }

        controller.commitComposition(client)
        client.bundleIDOverride = "com.example.editor"
        controller.activateServer(client)
        let python = coreFile("CodingPacks/python.json", for: "the Python pack from the core's CodingPacks")
        if let python, let pack = try? Data(contentsOf: python), (try? SuggestionsShared.packs.keep(pack, language: "python")) != nil {
            SuggestionsShared.packsChanged()
            controller.services.suggestions.codingPacks = { SuggestionsShared.codingPacks }
            settings.codingLanguage = "python"
            controller.activateServer(client)
            controller.composer.setInputMode(.chinese)
            let code = tr("代码（Python）", "Code (Python)")
            tapShift(controller, client)
            let english = controller.composer.input == .language(.english) && MenuBarIcon.shared.code == nil
            tapShift(controller, client)
            check(
                english && controller.composer.input == .code && controller.composer.inputLanguage == .english
                    && controller.notice == code && MenuBarIcon.shared.code == code,
                "a tap of Shift: 中 → English → Code, said (\(controller.notice ?? "-")), Code's mark on the menu bar icon")
            type("de", controller, client)
            let rowsShown = pump(timeout: 2) { !controller.session.panelModel().rows.isEmpty && CandidatePanel.shared.isShowing }
            let others = CandidatePanel.shared.overlapping
            check(
                rowsShown && others.isEmpty && CandidatePanel.shared.view.model.detail == code,
                "Code: \"de\"'s rows in the candidate panel, the notice on its footer (\(CandidatePanel.shared.view.model.detail ?? "-")), "
                    + "no other window of ours where they are (\(others.map { "\(Swift.type(of: $0)) \(NSStringFromRect($0.frame))" }))")
            _ = space(controller, client)
            check(client.inserted == ["de"] && controller.preedit.isEmpty, "…a space puts the word in as typed (\(client.inserted))")
            client.inserted.removeAll()
            type("pr", controller, client)
            let coded = pump(timeout: 2) { controller.session.panelModel().rows.contains { $0.text == "print" } }
            check(
                coded && controller.preedit == "pr" && client.inserted.isEmpty,
                "Code: \"pr\" held as marked text (\(controller.preedit)) offers the pack's print (\(controller.session.panelModel().rows.map(\.text)))"
            )
            let down = press(controller, client, "", code: VirtualKey.down), moved = controller.session.panelModel().highlighted
            let up = press(controller, client, "", code: VirtualKey.up)
            check(
                down && up && moved == 1 && controller.session.panelModel().highlighted == 0 && controller.preedit == "pr",
                "…↓ and ↑ move the chosen row with the word still marked (\(controller.preedit))")
            snapshot("suggestions-code", in: snapshotDirectory)
            let panel = controller.session.panelModel()
            check(
                panel.highlighted == 0 && !panel.rows.contains { $0.comment.contains("Python") },
                "…the first row chosen, drawn selected (⏎ takes it), no row naming the language (\(panel.rows.map(\.comment)))")
            if let index = panel.rows.firstIndex(where: { $0.text == "print" && $0.comment != tr("关键字", "keyword") }) {
                for _ in 0..<index { press(controller, client, "", code: VirtualKey.down) }
                press(controller, client, "\r", code: VirtualKey.returnKey)
            }
            check(
                client.inserted.last == "print()" && controller.preedit.isEmpty,
                "…⏎ puts the snippet in as \"print()\" in place of the word held (\(client.inserted.last ?? "-"))")

            (TranslateModeShared.shiftHeld, TranslateModeShared.pointer, TranslateModeShared.stickyKeys) = ({ true }, { .zero }, { false })
            _ = controller.handle(event("", code: VirtualKey.leftShift, flags: .shift, type: .flagsChanged), client: client)
            let refused = pump(timeout: 1.5) { controller.notice == tr("代码输入里不能边打边译", "Translate as You Type isn't available in Code") }
            _ = controller.handle(event("", code: VirtualKey.leftShift, flags: [], type: .flagsChanged), client: client)
            check(
                refused && !TranslateModeShared.state.isOn && controller.composer.input == .code,
                "a long press of Shift in Code: \(controller.notice ?? "-"), the input still Code")
            (TranslateModeShared.shiftHeld, TranslateModeShared.pointer, TranslateModeShared.stickyKeys) = (
                saved.shiftHeld, saved.pointer, saved.stickyKeys
            )
            tapShift(controller, client)
            check(
                controller.composer.input == .language(.chinese) && MenuBarIcon.shared.code == nil,
                "…a tap of Shift: back to Chinese, the menu bar icon as before")

            controller.commitComposition(client)
            settings.appProfiles["com.example.code"] = AppProfile()
            settings.appProfiles["com.example.code"]?.startingInput = .code
            client.bundleIDOverride = "com.example.code"
            controller.activateServer(client)
            let started = controller.composer.input == .code && MenuBarIcon.shared.code == code
            controller.commitComposition(client)
            client.bundleIDOverride = "com.example.editor"
            controller.activateServer(client)
            check(
                started && controller.composer.input == .language(.chinese) && MenuBarIcon.shared.code == nil,
                "an app set to start in Code starts there, another in Chinese (\(controller.composer.input))")
            try? SuggestionsShared.packs.remove("python")
            SuggestionsShared.packsChanged()
        } else if let python {
            check(false, "the Python pack from \(python.path)")
        }
    }
}

extension SelfTest {
    static func testRowsScroll(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("Suggestions: 5 rows shown of up to 100, ↓ and the wheel move the choice through them", needs: .composing)
        let saved = (services: controller.services.suggestions, plugins: controller.services.plugins)
        let folder = snapshotDirectory.appendingPathComponent("suggestions-scroll", isDirectory: true)
        defer {
            (controller.services.suggestions, controller.services.plugins) = (saved.services, saved.plugins)
            try? FileManager.default.removeItem(at: folder)
            controller.commitComposition(client)
            client.bundleIDOverride = nil
            controller.activateServer(client)
            controller.composer.setInputMode(settings.defaultInput)
            client.inserted.removeAll()
            if let notice = controller.notice { controller.endNotice(notice) }
        }
        let issues = (7001...7023).map { (number: $0, title: "Issue \($0)", state: "open") }
        guard let approval = useGitHubPlugin(controller, in: folder, issues: issues) else { return }
        controller.services.suggestions.settings = { SuggestionsSettings(enabled: [approval], insert: .id) }
        controller.commitComposition(client)
        client.bundleIDOverride = "com.example.editor"
        controller.activateServer(client)
        controller.composer.setInputMode(.english)
        client.inserted.removeAll()
        let panel = CandidatePanel.shared
        func shown() -> (rows: [String], highlighted: Int?, detail: String) {
            let model = panel.view.model
            return (model.rows.map { String($0.text.prefix(5)) }, model.highlighted, model.detail ?? "")
        }
        func numbers(_ range: ClosedRange<Int>) -> [String] { range.map { "#\($0)" } }
        type("#70", controller, client)
        let listed = pump(timeout: 5) { shown().rows == numbers(7001...7005) }
        let first = shown(), height = panel.frame.height
        check(
            listed && first.highlighted == 0 && first.detail.hasSuffix("1–5 / 23"),
            "\"#70\": 5 rows shown of 23 (\(first.rows)), the first chosen, the footer's right \"\(first.detail)\"")
        for _ in 1...5 { press(controller, client, "", code: VirtualKey.down) }
        let moved = shown()
        snapshot("suggestions-scrolled", in: snapshotDirectory)
        check(
            moved.rows == numbers(7002...7006) && moved.highlighted == 4 && moved.detail.hasSuffix("2–6 / 23")
                && panel.frame.height == height,
            "↓ past the fifth: the sixth chosen, the rows shown moved by one (\(moved.rows), \"\(moved.detail)\"), the panel as high "
                + "(\(Int(panel.frame.height)) pt)")
        func wheel(_ lines: Int32) {
            guard
                let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -lines, wheel2: 0, wheel3: 0)
                    .flatMap(NSEvent.init(cgEvent:))
            else { return }
            panel.view.scrollWheel(with: event)
        }
        wheel(3)
        let wheeled = shown()
        wheel(100)
        let last = shown()
        snapshot("suggestions-wheel", in: snapshotDirectory)
        check(
            wheeled.rows == numbers(7005...7009) && wheeled.highlighted == 4 && wheeled.detail.hasSuffix("5–9 / 23")
                && last.rows == numbers(7019...7023) && last.highlighted == 4 && last.detail.hasSuffix("19–23 / 23")
                && panel.frame.height == height,
            "the wheel moves the choice as ↓ does, the rows shown following it (#7009: \(wheeled.rows), \(String(describing: wheeled.highlighted)), "
                + "\"\(wheeled.detail)\"), stopping at the last (\(last.rows), \(String(describing: last.highlighted)), \"\(last.detail)\")"
        )
        wheel(-100)
        let top = shown()
        wheel(-1)
        let still = shown()
        check(
            top.rows == numbers(7001...7005) && top.highlighted == 0 && top.detail.hasSuffix("1–5 / 23") && still == top,
            "the wheel up stops at the first, never around to the last (\(top.rows), \(String(describing: top.highlighted)), \"\(top.detail)\"; "
                + "once more: \(still.rows), \(String(describing: still.highlighted)))")
        wheel(20)
        let chosen = shown()
        let entered = press(controller, client, "\r", code: VirtualKey.returnKey)
        check(
            chosen.rows == numbers(7017...7021) && chosen.highlighted == 4 && entered && client.inserted.last == "21"
                && controller.session.panelModel().rows.isEmpty,
            "Return after the wheel puts in the row chosen, shown (\(chosen.rows), \(String(describing: chosen.highlighted)): "
                + "\(client.inserted.last.map { "\"\($0)\"" } ?? "nothing")), the rows go")
        type(" #70", controller, client)
        let again = pump(timeout: 5) { shown().rows == ["#7021"] + numbers(7001...7004) }
        wheel(7)
        let clicked = shown()
        panel.view.pointer.clicked(1)
        _ = pump(timeout: 0.2) { false }
        check(
            again && clicked.rows == numbers(7003...7007) && client.inserted.last == "04" && controller.session.panelModel().rows.isEmpty,
            "\" #70\" (#7021, picked, first), the wheel to #7007 (\(clicked.rows)), a click on the second row shown puts #7004 in "
                + "(\(client.inserted.last.map { "\"\($0)\"" } ?? "nothing")), the rows go")
    }
}

extension SelfTest {
    static func testCustomSuggestions(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("Suggestions: a custom command's program as a source (a temporary sh script)", needs: .composing)
        let saved = (services: controller.services.suggestions, settings: settings)
        let folder = snapshotDirectory.appendingPathComponent("suggestions-command", isDirectory: true)
        defer {
            (controller.services.suggestions, settings) = (saved.services, saved.settings)
            try? FileManager.default.removeItem(at: folder)
            controller.commitComposition(client)
            client.bundleIDOverride = nil
            controller.activateServer(client)
            controller.composer.setInputMode(settings.defaultInput)
            client.inserted.removeAll()
            if let notice = controller.notice { controller.endNotice(notice) }
        }
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let script = folder.appendingPathComponent("tickets")
        let log = folder.appendingPathComponent("calls.log")
        let program = """
            #!/bin/sh
            printf '%s\\n' "$#:$*" >> '\(log.path)'
            if [ $# -eq 0 ]; then
              printf 'tk-12\\tFix login\\thttps://tickets.example.com/tk-12\\n'
              printf 'tk-123\\tSlow search\\thttps://tickets.example.com/tk-123\\n'
            else
              printf 'tk-%s9\\tFound for %s\\n' "$1" "$1"
            fi
            """
        guard (try? Data(program.utf8).write(to: script)) != nil,
            (try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)) != nil
        else {
            return check(false, "the self-test's program at \(script.path)")
        }
        let command = CustomCommand(
            name: "tk", type: .suggestions, summary: "Tickets", argv: [script.path], prefix: "tk-",
            query: true, queryMinChars: 2, insert: CustomCommand.InsertPreset.title.insert)
        check(
            command.isValid && command.problem(among: []) == nil,
            "the command is a source (\(String(describing: command.suggestionSource)))")
        var services = saved.services
        services.store = SuggestionsStore()
        services.cacheFolder = nil
        services.commandRuntime = CommandCompletionRunner()
        services.settings = { SuggestionsSettings(commands: [command]) }
        controller.services.suggestions = services
        settings.customCommands = [command]
        controller.commitComposition(client)
        client.bundleIDOverride = "com.example.editor"
        controller.activateServer(client)
        controller.composer.setInputMode(.english)
        client.inserted.removeAll()
        func calls() -> [String] { ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }

        type("tk-1", controller, client)
        let listed = pump(timeout: 5) { controller.session.panelModel().rows.map(\.text).starts(with: ["tk-12", "tk-123"]) }
        check(
            listed && calls() == ["0:"],
            "\"tk-1\": the program's list as rows (\(controller.session.panelModel().rows.map(\.text))), run with no argument (\(calls()))")
        type("2", controller, client)
        let queried = pump(timeout: 5) { controller.session.panelModel().rows.map(\.text) == ["tk-12", "tk-123", "tk-129"] }
        let model = controller.session.panelModel()
        check(
            queried && calls().contains("1:12") && (model.footer + " " + (model.detail ?? "")).contains("Tickets"),
            "\"tk-12\": the query's row too (\(model.rows.map(\.text))), asked with \"12\" (\(calls())), the footer naming it")
        snapshot("suggestions-command", in: snapshotDirectory)
        check(
            CandidatePanel.shared.isShowing && CandidatePanel.shared.view.model.rows.count == model.rows.count,
            "…drawn in the candidate panel")
        check(
            press(controller, client, "\t", code: VirtualKey.tab) && client.inserted.last == " Fix login",
            "Tab inserts what wasn't typed of \"tk-12 Fix login\": \"\(client.inserted.last ?? "")\"")

        let python = coreFile("CodingPacks/python.json", for: "the Python pack from the core's CodingPacks")
        if let python, let pack = try? Data(contentsOf: python), (try? SuggestionsShared.packs.keep(pack, language: "python")) != nil {
            SuggestionsShared.packsChanged()
            controller.services.suggestions.codingPacks = { SuggestionsShared.codingPacks }
            settings.codingLanguage = "python"
            controller.commitComposition(client)
            controller.activateServer(client)
            controller.composer.setInput(.code)
            client.inserted.removeAll()
            type("tk-1", controller, client)
            let coded = pump(timeout: 5) { controller.session.panelModel().rows.map(\.text).starts(with: ["tk-12", "tk-123"]) }
            let codeModel = controller.session.panelModel()
            check(
                coded && controller.composer.input == .code && codeModel.highlighted == 0,
                "Code: \"tk-1\" shows its rows (\(codeModel.rows.map(\.text))), the first chosen and drawn selected")
            check(
                press(controller, client, "\r", code: VirtualKey.returnKey) && client.inserted.last == "2 Fix login",
                "…and Return puts it in, with its title (\(client.inserted))")
            controller.commitComposition(client)
            settings.codingLanguage = saved.settings.codingLanguage
            try? SuggestionsShared.packs.remove("python")
            SuggestionsShared.packsChanged()
        } else if let python {
            check(false, "the Python pack from \(python.path)")
        }

        func typedAfterTheMagicKey(_ name: String) -> (listed: Bool, app: String, said: String) {
            controller.commitComposition(client)
            controller.activateServer(client)
            controller.composer.setInputMode(.english)
            client.inserted.removeAll()
            if let notice = controller.notice { controller.endNotice(notice) }
            var (listed, app) = (false, "")
            func key(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = []) {
                let count = client.inserted.count
                let handled = press(controller, client, characters, code: code, flags: flags)
                app += client.inserted.dropFirst(count).joined() + (handled ? "" : characters)
                listed =
                    listed || controller.composer.paletteMatches.contains { $0.name == "tk" }
                    || controller.composer.oneAtRows.contains { $0.command?.name == "tk" }
            }
            key("@", code: 0x13, flags: .shift)
            for letter in name { key(String(letter), code: keyCodes[letter] ?? 0) }
            key("\u{1B}", code: VirtualKey.escape)
            let said = controller.notice ?? ""
            controller.commitComposition(client)
            return (listed, app, said)
        }
        let before = calls().count
        let tk = typedAfterTheMagicKey("tk"), tz = typedAfterTheMagicKey("tz")
        check(
            !tk.listed && tk.app.hasPrefix("@tk") && tk.app == tz.app.replacingOccurrences(of: "tz", with: "tk") && tk.said == tz.said
                && calls().count == before,
            "\"@tk\" Esc is not in the list and does what \"@tz\" does: \(tk.app.debugDescription) (\(tz.app.debugDescription)), "
                + "said \(tk.said.debugDescription), nothing run (\(calls().count - before))")
        for _ in 0..<3 { press(controller, client, "\u{1B}", code: VirtualKey.escape) }
    }
}
