import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R1 ("One time format"), written from the spec
// (aio-notes/cleanup079/SPEC-r1.md, "The time format" and R1) by a separate agent (AGENTS.md rule 11): the implementer
// never edits this file; if a test looks wrong, say so in the PR.
//
// The one format is `RelativeTime.Style.short` as it is today: "just now" / 「刚刚」, "5 min ago" / 「5 分钟前」,
// "2 hr ago" / 「2 小时前」, "1 day ago" / 「1 天前」, "3 days ago" / 「3 天前」. Every "how long ago" the panel and the
// settings say goes through it:
//   R1.1 a recent question's age (the row's grey text under "@question "),
//   R1.2 a saved answer's detail ("saved 2 hr ago", 「2 小时前保存」, 「刚刚保存」),
//   R1.3 the suggestions panel's list age ("2 hr ago", "1 day ago", "3 days ago"),
//   R1.4 iCloud's last sync, within a day ("3 hr ago"; a date and time after a day, as today).
// Read through what exists today: the composer's keys and its `questionHistory`, the presenter's rows and detail,
// `RelativeTime.ago` with the styles `.short` and `.shortThenDate` (`.words` may go: nothing here uses it), Troubleshoot's
// findings (`Doctor.findings`), and the suggestions world of SuggestionsAcceptanceTests.swift.
//
// Assumptions where the spec leaves a choice:
// 1. The ages are counted from the real clock (`Platform.current.clock`, as today); each date is set some seconds past
//    the whole unit, so a test that runs a few seconds long still reads the same words.
// 2. The sweep (`everyAgeIsSaidInTheOneFormat`): for every age, the panel's words (`InterfaceWords.ago`, which the recent
//    questions and the saved answer use today) and iCloud's within a day (`.shortThenDate`) are exactly `.short`'s.
@Suite(MacTerms())
struct Cleanup079TimeFormatAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    static let minute: TimeInterval = 60, hour: TimeInterval = 3600, day: TimeInterval = 86_400

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    /// "@question " with the recent questions `entries` (question, seconds ago), nothing typed after it.
    func recentQuestions(_ entries: [(String, TimeInterval)]) throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        let now = Date()
        var history = QuestionHistory()
        // Oldest first: `record` puts the newest on top.
        for (question, ago) in entries.sorted(by: { $0.1 > $1.1 }) {
            history.record(QuestionHistory.Entry(question: question, answer: "the answer to " + question, date: now.addingTimeInterval(-ago)))
        }
        c.questionHistory = history
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        try #require(c.questionMatches.count == entries.count, "the premise: the recent questions listed: \(c.draft)")
        return c
    }

    func presenter(_ language: String) -> PanelPresenter { PanelPresenter(config: .default, language: language, terms: .mac) }

    /// The grey text beside the recent question `question`.
    func age(of question: String, _ model: PanelModel) -> String? {
        model.rows.first { $0.text.contains(question) }?.comment
    }

    // MARK: - R1.1 A recent question's age

    @Test func r1_1_aRecentQuestionsAgeIsInTheOneFormat() throws {
        let c = try recentQuestions([("minutes question", 3 * Self.minute + 20), ("hours question", 2 * Self.hour + 5 * Self.minute),
                                     ("week question", 7 * Self.day + Self.hour), ("fresh question", 10)])
        let en = presenter("en").model(for: c)
        #expect(age(of: "minutes question", en) == "3 min ago", "was \"3 minutes ago\": \(en.rows.map(\.comment))")
        #expect(age(of: "hours question", en) == "2 hr ago", "was \"2 hours ago\": \(en.rows.map(\.comment))")
        #expect(age(of: "week question", en) == "7 days ago", "was \"1 week ago\": \(en.rows.map(\.comment))")
        #expect(age(of: "fresh question", en) == "just now", "\(en.rows.map(\.comment))")
        let zh = presenter("zh-Hans").model(for: c)
        #expect(age(of: "minutes question", zh) == "3 分钟前", "\(zh.rows.map(\.comment))")
        #expect(age(of: "hours question", zh) == "2 小时前", "was 「2小时前」 (no space): \(zh.rows.map(\.comment))")
        #expect(age(of: "week question", zh) == "7 天前", "\(zh.rows.map(\.comment))")
        #expect(age(of: "fresh question", zh) == "刚刚", "\(zh.rows.map(\.comment))")
    }

    @Test func r1_1_threeHoursInChineseHasASpace() throws {
        let c = try recentQuestions([("three hours", 3 * Self.hour + 30)])
        let zh = presenter("zh-Hans").model(for: c)
        #expect(age(of: "three hours", zh) == "3 小时前", "was 「3小时前」 (ICU, no space): \(zh.rows.map(\.comment))")
        #expect(age(of: "three hours", presenter("en").model(for: c)) == "3 hr ago")
    }

    // MARK: - R1.2 A saved answer's detail

    /// The recent question picked again with its digit: its saved answer shown, its detail on the footer's right.
    func savedAnswer(_ ago: TimeInterval) throws -> Composer {
        let c = try recentQuestions([("what is rust", ago)])
        _ = c.handleKeyDown(k("1"))
        try #require(c.showsSavedAnswer && c.savedAnswerDate != nil, "the premise: the saved answer shown")
        return c
    }

    @Test func r1_2_aSavedAnswerSaysWhenItWasSavedInTheOneFormat() throws {
        let c = try savedAnswer(2 * Self.hour + 5 * Self.minute)
        #expect(presenter("en").model(for: c).detail == "saved 2 hr ago",
                "was \"saved 2 hours ago\": \(String(describing: presenter("en").model(for: c).detail))")
        #expect(presenter("zh-Hans").model(for: c).detail == "2 小时前保存",
                "was 「保存于2小时前」: \(String(describing: presenter("zh-Hans").model(for: c).detail))")
    }

    @Test func r1_2_aSavedAnswerOfThreeHoursAndOfDays() throws {
        let three = try savedAnswer(3 * Self.hour + 30)
        #expect(presenter("zh-Hans").model(for: three).detail == "3 小时前保存",
                "\(String(describing: presenter("zh-Hans").model(for: three).detail))")
        #expect(presenter("en").model(for: three).detail == "saved 3 hr ago")
        let days = try savedAnswer(3 * Self.day + Self.hour)
        #expect(presenter("en").model(for: days).detail == "saved 3 days ago", "\(String(describing: presenter("en").model(for: days).detail))")
        #expect(presenter("zh-Hans").model(for: days).detail == "3 天前保存", "\(String(describing: presenter("zh-Hans").model(for: days).detail))")
    }

    @Test func r1_2_aSavedAnswerOfUnderAMinuteIsJustNow() throws {
        let c = try savedAnswer(5)
        #expect(presenter("zh-Hans").model(for: c).detail == "刚刚保存",
                "the pattern is 「\\(ago)保存」: \(String(describing: presenter("zh-Hans").model(for: c).detail))")
        #expect(presenter("en").model(for: c).detail == "saved just now", "\(String(describing: presenter("en").model(for: c).detail))")
    }

    // MARK: - R1.3 The suggestions panel's list age

    func inEnglish(_ body: () throws -> Void) async rethrows { try await withInterfaceLanguage("en", body) }

    /// "#7" typed with the GitHub issues listed `ago` seconds ago: the footer and its right side.
    func listFooter(fetched ago: TimeInterval) throws -> String {
        let world = SuggestionsWorld()
        try world.github(fetchedAt: world.clock.now.addingTimeInterval(-ago))
        world.runtime.holdLoads = false
        let field = world.field()
        field.type("#7")
        #expect(field.waitForIssues(["#7001", "#7002", "#7090", "#7100", "#789"]))
        return field.footer
    }

    @Test func r1_3_theSuggestionsListsAgeIsInTheOneFormat() async throws {
        try await inEnglish {
            let hours = try listFooter(fetched: 2 * Self.hour + Self.minute)
            #expect(hours.contains("2 hr ago") && !hours.contains("2 h ago"), "was \"2 h ago\": \(hours)")
            let oneDay = try listFooter(fetched: Self.day + Self.hour)
            #expect(oneDay.contains("1 day ago") && !oneDay.contains("1 d ago"), "was \"1 d ago\": \(oneDay)")
            let days = try listFooter(fetched: 3 * Self.day + Self.hour)
            #expect(days.contains("3 days ago") && !days.contains("3 d ago"), "was \"3 d ago\": \(days)")
        }
    }

    /// Must not change: "12 min ago" as today, and nothing under 10 minutes.
    @Test func r1_3_minutesAsTodayAndNothingUnderTenMinutes() async throws {
        try await inEnglish {
            let twelve = try listFooter(fetched: 12 * Self.minute + 10)
            #expect(twelve.contains("12 min ago"), "\(twelve)")
            let five = try listFooter(fetched: 5 * Self.minute)
            #expect(!five.contains("ago") && !five.contains("just now"), "under 10 minutes the age isn't said: \(five)")
        }
    }

    // MARK: - R1.4 iCloud's last sync

    /// Troubleshoot's finding for iCloud sync, last synced `ago` seconds before it was checked.
    func iCloudFinding(_ ago: TimeInterval, chinese: Bool) -> String {
        var facts = Doctor.Facts()
        facts.iCloudSync.enabled = true
        facts.iCloudSync.available = true
        let checked = Date(timeIntervalSince1970: 1_800_000_000)
        facts.iCloudSync.checked = checked
        facts.iCloudSync.lastSync = checked.addingTimeInterval(-ago)
        return Doctor.findings(facts, chinese: chinese).first { $0.area == .iCloudSync }?.title ?? ""
    }

    @Test func r1_4_iCloudsLastSyncWithinADaySaysHr() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RelativeTime.ago(t0, now: t0 + 3 * Self.hour, language: "en", style: .shortThenDate) == "3 hr ago", "was \"3 h ago\"")
        #expect(RelativeTime.ago(t0, now: t0 + 23 * Self.hour + 59 * Self.minute, language: "en", style: .shortThenDate) == "23 hr ago")
        #expect(iCloudFinding(3 * Self.hour, chinese: false) == "Synced through iCloud 3 hr ago", "\(iCloudFinding(3 * Self.hour, chinese: false))")
        #expect(iCloudFinding(3 * Self.hour, chinese: true) == "已通过 iCloud 同步（3 小时前）")
    }

    /// Must not change: minutes as today; after one day a date and time, not an age.
    @Test func r1_4_iCloudStillShowsADateAfterOneDay() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RelativeTime.ago(t0, now: t0 + 2 * Self.minute, language: "en", style: .shortThenDate) == "2 min ago")
        #expect(RelativeTime.ago(t0, now: t0 + 30, language: "en", style: .shortThenDate) == "just now")
        let later = RelativeTime.ago(t0, now: t0 + Self.day, language: "en", style: .shortThenDate)
        #expect(later.contains("2027") && !later.contains("ago"), "a date and time after a day: \(later)")
        #expect(iCloudFinding(2 * Self.minute, chinese: false) == "Synced through iCloud 2 min ago")
    }

    // MARK: - The format itself, and the sweep

    /// Must not change: `.short`, the format, as the spec's table gives it (the 9 places that use it today keep it).
    @Test func theFormatIsShortAsToday() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let table: [(TimeInterval, String, String)] = [
            (30, "just now", "刚刚"), (5 * Self.minute, "5 min ago", "5 分钟前"), (59 * Self.minute, "59 min ago", "59 分钟前"),
            (Self.hour, "1 hr ago", "1 小时前"), (2 * Self.hour, "2 hr ago", "2 小时前"), (23 * Self.hour, "23 hr ago", "23 小时前"),
            (Self.day, "1 day ago", "1 天前"), (3 * Self.day, "3 days ago", "3 天前"),
        ]
        for (seconds, english, chinese) in table {
            #expect(RelativeTime.ago(t0, now: t0 + seconds, language: "en", style: .short) == english, "\(seconds) s")
            #expect(RelativeTime.ago(t0, now: t0 + seconds, language: "zh-Hans", style: .short) == chinese, "\(seconds) s")
        }
    }

    /// The rule ("one format for every how long ago"), for a string added later too: the panel's words for an age are
    /// `.short`'s, at every age from a second to 800 days; iCloud's are within a day.
    @Test func everyAgeIsSaidInTheOneFormat() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var ages: [TimeInterval] = Array(stride(from: 1, to: 2 * Self.hour, by: 37))
        ages += Array(stride(from: 2 * Self.hour, to: 3 * Self.day, by: 1613))
        ages += Array(stride(from: 3 * Self.day, to: 800 * Self.day, by: 0.73 * Self.day))
        for language in ["en", "zh-Hans"] {
            let words = InterfaceWords(language: language)
            let differing = ages.filter {
                words.ago(now - $0, now: now) != RelativeTime.ago(now - $0, now: now, language: language, style: .short)
            }
            let said = differing.prefix(3).map { words.ago(now - $0, now: now) }
            let format = differing.prefix(3).map { RelativeTime.ago(now - $0, now: now, language: language, style: .short) }
            #expect(differing.isEmpty, "\(language): the panel says \(said) where the format says \(format)")
            let withinADay = ages.filter { $0 < Self.day }.filter {
                RelativeTime.ago(now - $0, now: now, language: language, style: .shortThenDate)
                    != RelativeTime.ago(now - $0, now: now, language: language, style: .short)
            }
            #expect(withinADay.isEmpty, "\(language): iCloud within a day differs at \(withinADay.prefix(3)) s")
        }
    }

    /// Must not change: the report's log lines are English diagnostic text ("5 min ago", "2.5 h ago").
    @Test func theReportsLogLinesStayAsTheyAre() {
        #expect(RecentProblems.ago(5 * Self.minute) == "5 min ago")
        #expect(RecentProblems.ago(2.5 * Self.hour) == "2.5 h ago")
    }
}
