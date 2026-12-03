import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// 0.7.7 (owner's decision, 2026-12-02: honour a plugin's terminal template), written from the spec by the tests' author:
/// in terminals and code editors a plugin's row puts in the source's own `insert.terminal` template while the user chose
/// no other Insert (`"terminal": "{arg}"` puts in the arg, not `{match}`); no `terminal` key, `{match}`; `terminal: null`,
/// no rows (`SuggestionsRowsAcceptanceTests.aNullTerminalTemplateMeansNoRowsInTerminalsAndCodeEditors`); the user's
/// choice still wins; a template that would take the token's place is skipped where the field doesn't tell where its
/// text is (a terminal), for the next. The rig: SuggestionsAcceptanceTests.swift.
@Suite(.serialized, SuggestionsOneAtATime())
struct SuggestionsTerminalTemplatesAcceptanceTests {
    func inEnglish(_ body: () throws -> Void) async rethrows { try await withInterfaceLanguage("en", body) }

    static let url = "https://github.com/octo-org/octo-repo/issues/7781"

    /// An issue whose arg isn't its match: what `{arg}` puts in is told from what `{match}` does.
    static let issue = CompletionItem(match: "#7781", title: "One", arg: "#7781-one", variables: ["title": "One", "url": url])

    /// A terminal (it tells nothing of where its text is) and a code editor.
    static let places: [(app: String, terminal: Bool)] = [("com.apple.Terminal", true), (SuggestionsApps.vsCode, false)]

    /// What the first row for "#7" puts in with Tab in `app`, the plugin's `insert` being `insert`.
    func put(insert: String, app: String, terminal: Bool, choose: (SuggestionsWorld) -> Void = { _ in }) throws -> String {
        let world = SuggestionsWorld()
        choose(world)
        try world.github(items: [Self.issue], manifest: SuggestionsPlugins.githubManifest(query: false, insert: insert))
        let field = world.field(app: app, terminal: terminal)
        field.type("#7")
        #expect(field.waitForIssues(["#7781"]), "\(app): \(field.issuesShown)")
        #expect(field.press(SuggestionKeys.tab), "\(app): Tab picks the row")
        return field.document
    }

    /// `"terminal": "{arg}"`: the arg goes in, in terminals and code editors; elsewhere the default.
    @Test func aPluginsTerminalTemplateGoesIn() async throws {
        try await inEnglish {
            let insert = #"{ "default": "{match}", "terminal": "{arg}" }"#
            for place in Self.places {
                let got = try put(insert: insert, app: place.app, terminal: place.terminal)
                #expect(got == "#7781-one", "\(place.app): \(got)")
            }
            let elsewhere = try put(insert: insert, app: SuggestionsApps.editor, terminal: false)
            #expect(elsewhere == "#7781", "elsewhere: the default: \(elsewhere)")
        }
    }

    /// Several `terminal` templates: the first whose variables the item all has.
    @Test func theFirstTerminalTemplateTheItemHasGoesIn() async throws {
        try await inEnglish {
            let insert = #"{ "default": "{match}", "terminal": ["{arg} {branch}", "{arg} {url}"] }"#
            for place in Self.places {
                let got = try put(insert: insert, app: place.app, terminal: place.terminal)
                #expect(got == "#7781-one \(Self.url)", "\(place.app): \(got)")
            }
        }
    }

    /// No `terminal` key: `{match}` there, whatever the default.
    @Test func withoutATerminalKeyTheMatchGoesIn() async throws {
        try await inEnglish {
            let insert = #"{ "default": "{arg} {url}" }"#
            for place in Self.places {
                let got = try put(insert: insert, app: place.app, terminal: place.terminal)
                #expect(got == "#7781", "\(place.app): \(got)")
            }
            let elsewhere = try put(insert: insert, app: SuggestionsApps.editor, terminal: false)
            #expect(elsewhere == "#7781-one \(Self.url)", "elsewhere: the default: \(elsewhere)")
        }
    }

    /// The user's Insert (With title, everywhere; ID only, for one app) wins over the plugin's terminal template.
    @Test func theUsersChoiceWins() async throws {
        try await inEnglish {
            let insert = #"{ "default": "{match}", "terminal": "{arg} {url}" }"#
            for place in Self.places {
                let titled = try put(insert: insert, app: place.app, terminal: place.terminal) { $0.switches.insert = .title }
                #expect(titled == "#7781-one One", "\(place.app), With title: \(titled)")
                let id = try put(insert: insert, app: place.app, terminal: place.terminal) { $0.switches.appInserts = [place.app: .id] }
                #expect(id == "#7781-one", "\(place.app), ID only for the app: \(id)")
            }
        }
    }

    /// A terminal template that takes the token's place (a link) is skipped in a terminal, which doesn't tell where its
    /// text is, for the next; in a code editor that tells, it takes the token's place.
    @Test func aReplacingTerminalTemplateIsSkippedWhereTheFieldDoesNotTell() async throws {
        try await inEnglish {
            let insert = #"{ "default": "{match}", "terminal": ["[{title}]({url})", "{arg}"] }"#
            let terminal = try put(insert: insert, app: "com.apple.Terminal", terminal: true)
            #expect(terminal == "#7781-one", "a terminal: the next: \(terminal)")
            let editor = try put(insert: insert, app: SuggestionsApps.vsCode, terminal: false)
            #expect(editor == "[One](\(Self.url))", "a code editor that tells: the link: \(editor)")
        }
    }
}
