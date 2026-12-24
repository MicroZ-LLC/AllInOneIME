import Foundation
import Testing

@Suite(.serialized)
struct LarkSuggestionPanelAcceptanceTests {
    typealias Shown = LarkSuggestion.Shown
    typealias Press = LarkSuggestion.Press
    typealias Recognition = LarkChromiumRecognitionAcceptanceTests

    enum Build { case native, electron, webView, likeChrome }

    struct App {
        let id: String, name: String, build: Build
        init(_ id: String, _ name: String, _ build: Build) { (self.id, self.name, self.build) = (id, name, build) }
    }

    enum Way: String, CaseIterable, CustomTestStringConvertible {
        case handedOver = "the app hands the key over"
        case keyTap = "the key tap sees the key first"
        var testDescription: String { rawValue }
    }

    static let lark = App("com.larksuite.larkApp", "Lark", .likeChrome)
    static let ownName = [lark, App("com.electron.lark", "Feishu", .likeChrome), App("com.bytedance.macos.feishu", "Feishu Beta", .likeChrome)]
    static let others = [
        App("com.tinyspeck.slackmacgap", "Slack", .electron), App("com.hnc.Discord", "Discord", .electron),
        App("com.electron.lark", "Lark built with Electron", .electron), App("com.microsoft.teams2", "Microsoft Teams", .webView),
        App("com.tencent.xinWeChat", "WeChat", .native), App("net.whatsapp.WhatsApp", "WhatsApp", .native),
        App("com.apple.MobileSMS", "Messages", .native), App("com.google.Chrome", "Google Chrome", .likeChrome),
        App("com.apple.TextEdit", "TextEdit", .native), App("com.example.acme", "Acme", .likeChrome),
    ]

    static let typed = "Hello wor", promise = "I will call you tomorrow at 3pm"
    static let shift: UInt = 0x2_0000, command: UInt = 0x10_0000, keypad: UInt = 0x20_0000
    static let enter = Press(code: 36, characters: "\r"), keypadEnter = Press(code: 76, characters: "\u{3}", flags: keypad)
    static let tab = Press(code: 48, characters: "\t"), escape = Press(code: 53, characters: "\u{1B}")

    static func bundle(of app: App, in folder: URL) throws -> URL {
        switch app.build {
        case .native: try Recognition.bundle(app.name, directories: [], in: folder)
        case .electron: try Recognition.bundle(app.name, directories: ["Electron Framework.framework/Versions/A/Resources"], in: folder)
        case .webView: try Recognition.bundle(app.name, directories: ["MSWebView2.framework/Versions/A/Resources"], in: folder)
        case .likeChrome: try Recognition.brandedChromium(app.name, name: app.name, version: "147.0.7727.149", in: folder)
        }
    }

    static func placed(_ apps: [App]) throws -> [(app: App, placed: LarkSuggestion.Placed)] {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hosts = try apps.map { LarkSuggestion.Host(app: $0.id, bundle: try bundle(of: $0, in: folder).path) }
        let placed = try LarkSuggestionChild.run(LarkSuggestion.Request(hosts: hosts)).placed
        try #require(placed.map(\.app) == apps.map(\.id))
        return Array(zip(apps, placed))
    }

    static func play(_ rounds: [LarkSuggestion.Round], watchesThePointer: Bool = false) throws -> [LarkSuggestion.Played] {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let host = LarkSuggestion.Host(app: lark.id, bundle: try bundle(of: lark, in: folder).path)
        let request = LarkSuggestion.Request(hosts: [host], rounds: rounds, watchesThePointer: watchesThePointer)
        let played = try LarkSuggestionChild.run(request).rounds
        try #require(played.map(\.steps.count) == rounds.map(\.acts.count))
        return played
    }

    static func rounds(_ presses: [[Press]], after typed: String = typed, _ way: Way) throws -> [LarkSuggestion.Played] {
        try play(presses.map { LarkSuggestion.Round(typed: typed, acts: $0.map { .press($0) }, atTheKeyTap: way == .keyTap) })
    }

    static func isInThePanel(_ shown: Shown, _ text: String) -> Bool {
        shown.panel == ["Tab  \(text)"] && isAPanelLine(shown)
    }

    static func isAPanelLine(_ shown: Shown) -> Bool {
        shown.panel.count == 1 && shown.panel.allSatisfy { $0.hasPrefix("Tab  ") } && shown.footer == "Tab accept · Esc dismiss"
            && shown.afterTheText == nil && !shown.wasAfterTheText && !shown.panelCoversTheLine
    }

    static func isAfterTheText(_ shown: Shown, _ text: String) -> Bool {
        shown.afterTheText == text && shown.atTheCaret && !shown.panelShows
    }

    @Test func inAChatAppBuiltLikeChromeUnderItsOwnNameASuggestionStandsInThePanelAndNeverAfterTheText() throws {
        for (app, placed) in try Self.placed(Self.ownName) {
            #expect(placed.known == "like Chrome, under its own name", "\(app.name) is taken for: \(placed.known)")
            #expect(Self.isInThePanel(placed.suggestion, LarkSuggestion.suggestion), "\(app.name), a suggestion: \(placed.suggestion)")
            #expect(Self.isInThePanel(placed.reminder, LarkSuggestion.reminder), "\(app.name), a reminder: \(placed.reminder)")
        }
    }

    @Test func inEveryOtherAppASuggestionStandsRightAfterTheText() throws {
        for (app, placed) in try Self.placed(Self.others) {
            #expect(Self.isAfterTheText(placed.suggestion, LarkSuggestion.suggestion), "\(app.name), a suggestion: \(placed.suggestion)")
            #expect(Self.isAfterTheText(placed.reminder, LarkSuggestion.reminder), "\(app.name), a reminder: \(placed.reminder)")
        }
    }

    @Test func whileTheBuildOfLarkIsNotKnownYetASuggestionStandsAfterTheTextAndInThePanelOnceItIs() throws {
        let folder = try Recognition.folder()
        let bundle = try Self.bundle(of: Self.lark, in: folder)
        let versions = bundle.appendingPathComponent("Contents/Frameworks/Lark Framework.framework/Versions", isDirectory: true)
        try LarkProbeFailureAcceptanceTests.permit(0o000, versions)
        defer {
            try? LarkProbeFailureAcceptanceTests.permit(0o755, versions)
            try? FileManager.default.removeItem(at: folder)
        }
        let host = LarkSuggestion.Host(app: Self.lark.id, bundle: bundle.path, locked: versions.path)
        let placed = try LarkSuggestionChild.run(LarkSuggestion.Request(hosts: [host])).placed
        try #require(placed.map(\.known) == ["not known yet", "like Chrome, under its own name"])
        #expect(Self.isAfterTheText(placed[0].suggestion, LarkSuggestion.suggestion), "not known yet, a suggestion: \(placed[0].suggestion)")
        #expect(Self.isAfterTheText(placed[0].reminder, LarkSuggestion.reminder), "not known yet, a reminder: \(placed[0].reminder)")
        #expect(Self.isInThePanel(placed[1].suggestion, LarkSuggestion.suggestion), "known, a suggestion: \(placed[1].suggestion)")
        #expect(Self.isInThePanel(placed[1].reminder, LarkSuggestion.reminder), "known, a reminder: \(placed[1].reminder)")
    }

    @Test(arguments: Way.allCases) func returnSendsTheMessageAndTheSuggestionInThePanelIsGone(way: Way) throws {
        let commandEnter = Press(code: 36, characters: "\r", flags: Self.command)
        for round in try Self.rounds([[Self.enter, Self.tab], [Self.keypadEnter], [commandEnter]], way) {
            #expect(Self.isInThePanel(round.start, LarkSuggestion.suggestion), "before Return: \(round.start)")
            let sent = round.steps[0]
            #expect(!sent.taken && sent.sent == [Self.typed] && sent.text.isEmpty, "Return was kept from Lark: \(sent.sent) sent, \"\(sent.text)\" left")
            #expect(sent.atOnce.nothing && sent.later.nothing, "after Return: \(sent.atOnce), a second later \(sent.later)")
            #expect(round.steps.dropFirst().allSatisfy { !$0.taken && $0.text.isEmpty }, "a Tab after Return still put the suggestion in")
        }
    }

    @Test(arguments: Way.allCases) func shiftReturnGoesToTheAppAndTheSuggestionInThePanelIsGone(way: Way) throws {
        let round = try #require(try Self.rounds([[Press(code: 36, characters: "\r", flags: Self.shift)]], way).first)
        #expect(Self.isInThePanel(round.start, LarkSuggestion.suggestion), "before ⇧Return: \(round.start)")
        #expect(!round.steps[0].taken && round.steps[0].text == Self.typed + "\n" && round.steps[0].sent.isEmpty, "\"\(round.steps[0].text)\"")
        #expect(round.steps[0].atOnce.nothing && round.steps[0].later.nothing, "after ⇧Return: \(round.steps[0].atOnce)")
    }

    @Test(arguments: Way.allCases) func tabPutsTheSuggestionOfThePanelInAndReturnThenSendsItAll(way: Way) throws {
        let round = try #require(try Self.rounds([[Self.tab, Self.enter]], way).first)
        #expect(Self.isInThePanel(round.start, LarkSuggestion.suggestion), "before Tab: \(round.start)")
        let (taken, sent) = (round.steps[0], round.steps[1]), whole = Self.typed + LarkSuggestion.suggestion
        #expect(taken.taken && taken.text == whole && taken.sent.isEmpty, "after Tab: \"\(taken.text)\", \(taken.sent) sent")
        #expect(taken.atOnce.nothing && !taken.later.wasAfterTheText, "after Tab: \(taken.atOnce), a second later \(taken.later)")
        #expect(!sent.taken && sent.sent == [whole], "after Return: \(sent.sent) sent")
        #expect(sent.atOnce.nothing && sent.later.nothing, "after Return: \(sent.atOnce), a second later \(sent.later)")
    }

    @Test(arguments: Way.allCases) func escRemovesTheSuggestionInThePanelAndTheTextStays(way: Way) throws {
        let round = try #require(try Self.rounds([[Self.escape]], way).first)
        #expect(Self.isInThePanel(round.start, LarkSuggestion.suggestion), "before Esc: \(round.start)")
        let step = round.steps[0]
        #expect(step.taken && step.text == Self.typed && step.sent.isEmpty, "after Esc: \"\(step.text)\", taken: \(step.taken)")
        #expect(step.atOnce.nothing && step.later.nothing, "after Esc: \(step.atOnce), a second later \(step.later)")
    }

    @Test(arguments: Way.allCases) func aLetterGoesOnTypingWithTheSuggestionInThePanel(way: Way) throws {
        let (l, d, k) = (Press(code: 37, characters: "l"), Press(code: 2, characters: "d"), Press(code: 40, characters: "k"))
        let rounds = try Self.rounds([[l, d], [k]], way)
        for round in rounds { #expect(Self.isInThePanel(round.start, LarkSuggestion.suggestion), "before a letter: \(round.start)") }
        let (first, second, other) = (rounds[0].steps[0], rounds[0].steps[1], rounds[1].steps[0])
        #expect(!first.taken && first.text == Self.typed + "l", "after l: \"\(first.text)\"")
        #expect(Self.isInThePanel(first.later, "d, how are you?"), "after l, the first letter of the suggestion: \(first.later)")
        #expect(!second.taken && second.text == Self.typed + "ld", "after ld: \"\(second.text)\"")
        #expect(Self.isInThePanel(second.later, ", how are you?"), "after ld: \(second.later)")
        #expect(!other.taken && other.text == Self.typed + "k", "after k: \"\(other.text)\"")
        #expect(other.atOnce.nothing && !other.later.wasAfterTheText, "after k, another letter: \(other.atOnce), a second later \(other.later)")
    }

    @Test(arguments: Way.allCases) func withAReminderInThePanelReturnSendsTheMessageAndOnlyTabAddsTheReminder(way: Way) throws {
        let rounds = try Self.rounds([[Self.enter], [Self.tab], [Self.escape]], after: Self.promise, way)
        for round in rounds { #expect(Self.isAPanelLine(round.start), "before the key: \(round.start)") }
        let (sent, added, removed) = (rounds[0].steps[0], rounds[1].steps[0], rounds[2].steps[0])
        #expect(!sent.taken && sent.sent == [Self.promise] && sent.reminders == 0, "Return: \(sent.sent) sent, \(sent.reminders) reminders")
        #expect(sent.atOnce.nothing && sent.later.nothing, "after Return: \(sent.atOnce), a second later \(sent.later)")
        #expect(added.taken && added.reminders == 1 && added.text == Self.promise && added.sent.isEmpty, "Tab: \(added.reminders) reminders, \"\(added.text)\"")
        #expect(removed.taken && removed.reminders == 0 && removed.text == Self.promise, "Esc: \(removed.reminders) reminders, \"\(removed.text)\"")
        #expect(removed.atOnce.nothing && removed.later.nothing, "after Esc: \(removed.atOnce), a second later \(removed.later)")
    }
}
