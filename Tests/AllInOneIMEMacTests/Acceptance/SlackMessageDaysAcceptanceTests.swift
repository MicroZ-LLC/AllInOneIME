import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct SlackMessageDaysAcceptanceTests {
    typealias Piece = ConversationRows.Piece

    struct Said: Sendable {
        var text: String
        var at: String?

        init(_ text: String, at: String? = nil) { (self.text, self.at) = (text, at) }
    }

    static func moment(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text), "no moment: \(text)")
    }

    static func zone(_ name: String) throws -> TimeZone { try #require(TimeZone(identifier: name), "no time zone: \(name)") }

    static func lines(_ said: [Said], in zone: String) throws -> [String] {
        let pieces = try said.reversed().enumerated().map { index, message in
            Piece(text: message.text, row: index + 1, sent: try message.at.map(moment))
        }
        return ConversationRows.messages(pieces, timeZone: try Self.zone(zone))
    }

    static func day(_ sent: Date, in zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: sent)
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday else { return "no day" }
        return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][weekday - 1] + String(format: " %04ld-%02ld-%02ld", year, month, day)
    }

    @Test(arguments: [
        ("message-list_1792910394.459249", 1_792_910_394),
        ("message-list_1792910394.000001", 1_792_910_394),
        ("message-list_1792910394.999999", 1_792_910_394),
        ("threads-list_1700000001.000100", 1_700_000_001),
        ("1700000100.000100", 1_700_000_100),
        ("message-list_1000050000.000100", 1_000_050_000),
        ("message-list_4102358400.000100", 4_102_358_400),
    ])
    func anIdentifierTellsItsTimeToTheSecond(id: String, seconds: Int) {
        #expect(ConversationRows.sent(id) == Date(timeIntervalSince1970: TimeInterval(seconds)), "\(id)")
    }

    @Test(arguments: [
        nil, "", "message-list_0000000000.000001", "message-list_1700000000000divider", "message-list_1700000000000.D00EXAMPLE",
        "message-list_bottomSpacer", "message-list_999900000.000100", "message-list_4102488000.000100",
        "message-list_1700000000000.000100", "message-list_99999999999999999999.000100", "message-list_12.5", "D00EXAMPLE1", "msg-42",
    ] as [String?])
    func anIdentifierWithNoBelievableTimeTellsNone(id: String?) {
        #expect(ConversationRows.sent(id) == nil, "\(id ?? "no identifier")")
    }

    @Test func aPieceKeepsWhenItWasSent() {
        let sent = Date(timeIntervalSince1970: 1_792_910_394)
        #expect(Piece(text: "hi", row: 1, sent: sent).sent == sent)
        #expect(Piece(text: "hi", row: 1).sent == nil)
    }

    @Test func aDayIsWrittenAsItsEnglishWeekdayAndItsDate() throws {
        let lines = try Self.lines([
            Said("one", at: "2026-12-21T12:00:00Z"), Said("two", at: "2026-12-22T12:00:00Z"), Said("three", at: "2026-12-23T12:00:00Z"),
            Said("four", at: "2026-12-24T12:00:00Z"), Said("five", at: "2026-12-25T12:00:00Z"), Said("six", at: "2026-12-26T12:00:00Z"),
            Said("seven", at: "2026-12-27T12:00:00Z"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-12-21", "one", "Tue 2026-12-22", "two", "Wed 2026-12-23", "three", "Thu 2026-12-24", "four",
                          "Fri 2026-12-25", "five", "Sat 2026-12-26", "six", "Sun 2026-12-27", "seven"])
    }

    @Test func monthsAndDaysHaveTwoDigitsAndTheYearIsTheDaysOwn() throws {
        let lines = try Self.lines([
            Said("january", at: "2026-01-05T12:00:00Z"), Said("september", at: "2026-09-09T12:00:00Z"),
            Said("the year's last", at: "2026-12-31T12:00:00Z"), Said("the year's first", at: "2027-01-01T12:00:00Z"),
            Said("a leap day", at: "2028-02-29T12:00:00Z"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-01-05", "january", "Wed 2026-09-09", "september", "Thu 2026-12-31", "the year's last",
                          "Fri 2027-01-01", "the year's first", "Tue 2028-02-29", "a leap day"])
    }

    @Test func eachDayIsWrittenOnceAboveItsFirstMessage() throws {
        let lines = try Self.lines([
            Said("one", at: "2026-12-14T00:00:30Z"), Said("two", at: "2026-12-14T09:01:00Z"), Said("three", at: "2026-12-14T23:59:30Z"),
            Said("four", at: "2026-12-17T08:00:00Z"), Said("five", at: "2026-12-21T08:00:00Z"), Said("six", at: "2026-12-21T08:00:10Z"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-12-14", "one", "two", "three", "Thu 2026-12-17", "four", "Mon 2026-12-21", "five", "six"])
    }

    @Test func aWeekAMonthOrAYearLaterIsAnotherDay() throws {
        let lines = try Self.lines([
            Said("one", at: "2025-11-21T12:00:00Z"), Said("a month later", at: "2025-12-21T12:00:00Z"),
            Said("a year later", at: "2026-12-21T12:00:00Z"), Said("a week later", at: "2026-12-28T12:00:00Z"),
        ], in: "UTC")
        #expect(lines == ["Fri 2025-11-21", "one", "Sun 2025-12-21", "a month later", "Mon 2026-12-21", "a year later",
                          "Mon 2026-12-28", "a week later"])
    }

    struct Midnight: Sendable, CustomTestStringConvertible {
        var late: String
        var early: String
        var zone: String
        var days: [String]
        var testDescription: String { "\(late) and \(early) in \(zone)" }
    }

    static let midnights: [Midnight] = [
        Midnight(late: "2026-12-21T23:59:00-08:00", early: "2026-12-22T00:01:00-08:00", zone: "America/Los_Angeles",
                 days: ["Mon 2026-12-21", "Tue 2026-12-22"]),
        Midnight(late: "2026-12-21T23:59:00-08:00", early: "2026-12-22T00:01:00-08:00", zone: "Asia/Shanghai", days: ["Tue 2026-12-22"]),
        Midnight(late: "2026-12-21T23:59:00-08:00", early: "2026-12-22T00:01:00-08:00", zone: "UTC", days: ["Tue 2026-12-22"]),
        Midnight(late: "2026-12-21T23:59:00+08:00", early: "2026-12-22T00:01:00+08:00", zone: "Asia/Shanghai",
                 days: ["Mon 2026-12-21", "Tue 2026-12-22"]),
        Midnight(late: "2026-12-21T23:59:00+08:00", early: "2026-12-22T00:01:00+08:00", zone: "America/Los_Angeles",
                 days: ["Mon 2026-12-21"]),
        Midnight(late: "2026-12-21T23:59:00+08:00", early: "2026-12-22T00:01:00+08:00", zone: "UTC", days: ["Mon 2026-12-21"]),
        Midnight(late: "2026-12-21T23:59:00Z", early: "2026-12-22T00:01:00Z", zone: "UTC", days: ["Mon 2026-12-21", "Tue 2026-12-22"]),
        Midnight(late: "2026-12-21T23:59:00Z", early: "2026-12-22T00:01:00Z", zone: "America/Los_Angeles", days: ["Mon 2026-12-21"]),
        Midnight(late: "2026-12-21T23:59:00Z", early: "2026-12-22T00:01:00Z", zone: "Asia/Shanghai", days: ["Tue 2026-12-22"]),
    ]

    @Test(arguments: midnights)
    func aDayEndsAtTheZonesOwnMidnight(midnight: Midnight) throws {
        let lines = try Self.lines([Said("late", at: midnight.late), Said("early", at: midnight.early)], in: midnight.zone)
        let (first, last) = (try #require(midnight.days.first), try #require(midnight.days.last))
        #expect(lines == (first == last ? [first, "late", "early"] : [first, "late", last, "early"]))
        let zone = try Self.zone(midnight.zone)
        let worked = [Self.day(try Self.moment(midnight.late), in: zone), Self.day(try Self.moment(midnight.early), in: zone)]
        #expect(worked == [first, last], "premise: the walk's tests work out other days")
    }

    @Test func theDayTheClocksGoForwardIsOneDay() throws {
        let lines = try Self.lines([
            Said("the evening before", at: "2026-03-07T23:30:00-08:00"), Said("after midnight", at: "2026-03-08T00:30:00-08:00"),
            Said("after the change", at: "2026-03-08T03:01:00-07:00"), Said("that evening", at: "2026-03-08T23:30:00-07:00"),
            Said("the next day", at: "2026-03-09T00:30:00-07:00"),
        ], in: "America/Los_Angeles")
        #expect(lines == ["Sat 2026-03-07", "the evening before", "Sun 2026-03-08", "after midnight", "after the change", "that evening",
                          "Mon 2026-03-09", "the next day"])
    }

    @Test func theDayTheClocksGoBackIsOneDay() throws {
        let lines = try Self.lines([
            Said("the evening before", at: "2026-10-31T23:30:00-07:00"), Said("after midnight", at: "2026-11-01T00:30:00-07:00"),
            Said("half past one", at: "2026-11-01T01:30:00-07:00"), Said("half past one again", at: "2026-11-01T01:30:00-08:00"),
            Said("that evening", at: "2026-11-01T23:30:00-08:00"), Said("the next day", at: "2026-11-02T00:30:00-08:00"),
        ], in: "America/Los_Angeles")
        #expect(lines == ["Sat 2026-10-31", "the evening before", "Sun 2026-11-01", "after midnight", "half past one",
                          "half past one again", "that evening", "Mon 2026-11-02", "the next day"])
    }

    @Test func aDayTakesItsOwnSeasonsOffset() throws {
        let lines = try Self.lines([
            Said("winter, late", at: "2026-01-15T23:30:00-08:00"), Said("winter, early", at: "2026-01-16T00:30:00-08:00"),
            Said("summer, late", at: "2026-07-15T23:30:00-07:00"), Said("summer, early", at: "2026-07-16T00:30:00-07:00"),
        ], in: "America/Los_Angeles")
        #expect(lines == ["Thu 2026-01-15", "winter, late", "Fri 2026-01-16", "winter, early", "Wed 2026-07-15", "summer, late",
                          "Thu 2026-07-16", "summer, early"])
    }

    @Test func withNoZoneGivenTheDayIsTheUsersOwn() throws {
        let start = try Self.moment("2026-12-21T12:00:00Z")
        let hours = (0..<48).map { start + TimeInterval($0) * 3600 }
        var expected: [String] = []
        for (hour, sent) in hours.enumerated() {
            if !expected.contains(Self.day(sent)) { expected.append(Self.day(sent)) }
            expected.append("hour \(hour)")
        }
        let pieces = hours.indices.reversed().map { Piece(text: "hour \($0)", row: hours.count - $0, sent: hours[$0]) }
        #expect(ConversationRows.messages(pieces) == expected)
    }

    @Test func theMessagesAndTheirSidesStayAsTheyWere() throws {
        let list = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let theirs = CGRect(x: 40, y: 10, width: 360, height: 40), mine = CGRect(x: 500, y: 70, width: 460, height: 40)
        func pieces(_ monday: Date?, _ tuesday: Date?) -> [Piece] {
            [
                Piece(text: "👍 1", row: 1, label: true, sent: tuesday),
                Piece(text: "see https://example.com", row: 1, frame: mine, sent: tuesday),
                Piece(text: "https://example.com", row: 1, link: true, sent: tuesday),
                Piece(text: "10:31", row: 1, link: true, sent: tuesday),
                Piece(text: "Ann", row: 1, label: true, sent: tuesday),
                Piece(text: "typing…"),
                Piece(text: "two\nlines", row: 2, frame: theirs, sent: monday),
                Piece(text: "10:30", row: 2, link: true, sent: monday),
                Piece(text: "Bob", row: 2, label: true, sent: monday),
            ]
        }
        let utc = try Self.zone("UTC")
        let untimed = ConversationRows.messages(pieces(nil, nil), list: list, timeZone: utc)
        #expect(untimed == ["them: Bob 10:30 two lines", "me: Ann 10:31 see https://example.com"])
        let (monday, tuesday) = (try Self.moment("2026-12-21T10:30:00Z"), try Self.moment("2026-12-22T10:31:00Z"))
        let timed = ConversationRows.messages(pieces(monday, tuesday), list: list, timeZone: utc)
        #expect(timed == ["Mon 2026-12-21", "them: Bob 10:30 two lines", "Tue 2026-12-22", "me: Ann 10:31 see https://example.com"])
    }

    @Test func aRowThatTellsNoTimeStaysUnderTheDayWrittenLast() throws {
        let lines = try Self.lines([
            Said("one", at: "2026-12-21T09:00:00Z"), Said("no time"), Said("two", at: "2026-12-21T10:00:00Z"),
            Said("three", at: "2026-12-22T09:00:00Z"), Said("no time either"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-12-21", "one", "no time", "two", "Tue 2026-12-22", "three", "no time either"])
    }

    @Test func aRowThatTellsNoTimeBeforeTheFirstDayHasNoDay() throws {
        let lines = try Self.lines([Said("no time"), Said("one", at: "2026-12-21T09:00:00Z")], in: "UTC")
        #expect(lines == ["no time", "Mon 2026-12-21", "one"])
    }

    @Test func rowsThatTellNoTimeHaveNoDay() throws {
        let lines = try Self.lines([Said("one"), Said("two"), Said("three")], in: "UTC")
        #expect(lines == ["one", "two", "three"])
    }

    @Test func aMessageThatReadsLikeADayIsStillAMessage() throws {
        let lines = try Self.lines([
            Said("Tue 2026-12-22", at: "2026-12-21T09:00:00Z"), Said("one", at: "2026-12-22T09:00:00Z"),
            Said("Tue 2026-12-22", at: "2026-12-22T10:00:00Z"), Said("two", at: "2026-12-22T11:00:00Z"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-12-21", "Tue 2026-12-22", "Tue 2026-12-22", "one", "Tue 2026-12-22", "two"])
    }

    @Test func aDayWithNothingToReadHasNoLine() throws {
        let lines = try Self.lines([
            Said(" ", at: "2026-12-20T09:00:00Z"), Said("\n", at: "2026-12-21T09:00:00Z"), Said("one", at: "2026-12-21T10:00:00Z"),
            Said(" ", at: "2026-12-22T09:00:00Z"),
        ], in: "UTC")
        #expect(lines == ["Mon 2026-12-21", "one"])
    }

    static func tellADay() throws {
        let noon = try moment("2026-12-21T12:00:00Z")
        let plain = DateFormatter()
        plain.timeZone = try zone("UTC")
        plain.dateFormat = "EEE yyyy-MM-dd"
        print("PLAIN \(plain.string(from: noon))")
        for line in try lines([Said("hi", at: "2026-12-21T12:00:00Z")], in: "UTC") { print("LINE \(line)") }
    }

    @Test(arguments: ["zh_CN", "th_TH", "ja_JP@calendar=japanese", "ar_EG", "ar_SA"])
    func theUsersLanguageRegionAndCalendarChangeNothing(region: String) async throws {
        let child = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [region = region as String] in
            UserDefaults.standard.setVolatileDomain(["AppleLocale": region, "AppleLanguages": [String(region.prefix(2))]],
                                                    forName: UserDefaults.argumentDomain)
            try SlackMessageDaysAcceptanceTests.tellADay()
        }
        let told = String(decoding: child?.standardOutputContent ?? [], as: UTF8.self).split(separator: "\n").map(String.init)
        let plain = try #require(told.first { $0.hasPrefix("PLAIN ") }, "nothing told: \(told)")
        try #require(plain != "PLAIN Mon 2026-12-21", "premise: the child process doesn't run in \(region): \(told)")
        #expect(told.filter { $0.hasPrefix("LINE ") } == ["LINE Mon 2026-12-21", "LINE hi"], "in \(region): \(told)")
    }

    struct Message {
        var id: String?
        var sent: Date?
        var sender: String?
        var clock: String
        var text: String

        init(id: String?, _ sender: String?, _ clock: String, _ text: String) {
            (self.id, self.sender, self.clock, self.text) = (id, sender, clock, text)
        }

        init(_ sent: Date, _ sender: String?, _ clock: String, _ text: String) {
            self.init(id: "message-list_\(Int(sent.timeIntervalSince1970)).459249", sender, clock, text)
            self.sent = sent
        }

        var line: String { [sender, clock, text].compactMap { $0 }.joined(separator: " ") }
        var day: String { sent.map { SlackMessageDaysAcceptanceTests.day($0) } ?? "no day" }
    }

    struct Page {
        private var dump: [String] = []
        private var words: [(node: Int, attribute: String, text: String)] = []

        mutating func add(_ depth: Int, _ node: String, title: String? = nil, value: String? = nil) {
            if let title { words.append((dump.count, kAXTitleAttribute, title)) }
            if let value { words.append((dump.count, kAXValueAttribute, value)) }
            dump.append(String(repeating: "  ", count: depth) + node)
        }

        mutating func add(_ message: Message) {
            add(4, "AXGroup\(message.id.map { " id=\($0)" } ?? "") (0,100,800,60)")
            add(5, "AXGroup/AXDocument (0,100,800,60)")
            if let sender = message.sender { add(6, "AXButton (0,100,90,20)", title: sender) }
            add(6, "AXLink (90,100,60,20)")
            add(7, "AXStaticText (90,100,60,20)", value: message.clock)
            add(6, "AXGroup (0,120,800,40)")
            add(7, "AXStaticText (0,120,800,40)", value: message.text)
        }

        mutating func addDayRow(_ milliseconds: Int, _ text: String) {
            add(4, "AXGroup id=message-list_\(milliseconds).D00EXAMPLE (0,60,800,30)")
            add(5, "AXPopUpButton (300,60,150,30)", title: text)
            add(5, "AXStaticText (300,60,150,30)", value: text)
            add(4, "AXGroup id=message-list_\(milliseconds)divider (0,90,800,10)")
            add(5, "AXGroup/AXEmptyGroup (0,90,800,10)")
        }

        var tree: FixtureTree {
            var tree = FixtureTree(dump.joined(separator: "\n"))
            for word in words { tree.set(word.attribute, of: word.node, to: word.text) }
            return tree
        }
    }

    static func pane(native: Bool = false, _ addRows: (inout Page) -> Void) -> FixtureTree {
        var page = Page()
        page.add(0, "AXWindow/AXStandardWindow (0,0,800,800)", title: "general (Example)")
        page.add(1, native ? "AXGroup (0,0,800,800)" : "AXWebArea (0,0,800,800)")
        page.add(2, "AXGroup/AXApplicationDialog (0,0,800,800)")
        page.add(3, "AXList/AXContentList (0,40,800,640)")
        addRows(&page)
        page.add(3, "AXGroup (0,700,800,100)")
        page.add(4, "AXTextArea (10,710,780,40) <== FOCUSED")
        return page.tree
    }

    static func channel(_ days: [[Message]]) -> FixtureTree {
        pane { page in
            page.add(4, "AXGroup id=message-list_0000000000.000001 (0,40,800,20)")
            page.add(5, "AXStaticText (0,40,800,20)", value: "This is the start of the channel")
            for (index, messages) in days.enumerated() {
                page.addDayRow(1_700_000_000_000 + index * 86_400_000, "Day row \(index)")
                for message in messages { page.add(message) }
            }
            page.add(4, "AXGroup id=message-list_bottomSpacer (0,660,800,20)")
        }
    }

    static func thread(_ messages: [Message], beside channel: [Message], composerInList: Bool) -> FixtureTree {
        var page = Page()
        page.add(0, "AXWindow/AXStandardWindow (0,0,1200,800)", title: "general (Example)")
        page.add(1, "AXWebArea (0,0,1200,800)")
        page.add(2, "AXGroup/AXApplicationDialog (0,0,800,800)")
        page.add(3, "AXList/AXContentList (0,40,800,640)")
        for message in channel { page.add(message) }
        page.add(3, "AXGroup (0,700,800,100)")
        page.add(4, "AXTextArea (10,710,780,40)")
        page.add(2, "AXGroup/AXLandmarkComplementary (800,0,400,800)")
        page.add(3, "AXList/AXContentList (800,40,400,640)")
        for (index, message) in messages.enumerated() {
            var row = message
            if composerInList { row.id = message.id?.replacingOccurrences(of: "message-list", with: "threads-list") }
            page.add(row)
            guard index == 0 else { continue }
            page.add(4, "AXGroup (800,160,400,20)")
            page.add(5, "AXStaticText (800,160,400,20)", value: "\(messages.count - 1) replies")
        }
        page.add(composerInList ? 4 : 3, "AXGroup (800,700,400,100)")
        page.add(composerInList ? 5 : 4, "AXGroup (800,700,400,100)")
        page.add(composerInList ? 6 : 5, "AXTextArea (810,710,380,40) <== FOCUSED")
        return page.tree
    }

    static func read(_ tree: FixtureTree, characters: Int = ReplyContext.Limits.message, elements: Int = 6000) throws -> [String]? {
        var walk = ConversationWalk(tree: tree, characters: characters, elements: elements)
        let focused = try #require(tree.focused)
        guard let source = walk.source(above: focused) else { return nil }
        guard case let .conversation(_, lines, rows) = source else {
            Issue.record("not a conversation: \(source)")
            return nil
        }
        #expect(rows, "not read as a list's rows: \(lines)")
        return lines
    }

    static func twoMessagesADay() throws -> [Message] {
        let (monday, thursday) = (try moment("2026-12-14T14:23:20-08:00"), try moment("2026-12-17T09:05:10-08:00"))
        let latest = try moment("2026-12-21T16:41:30-08:00")
        return [
            Message(monday, "Alice Smith", "2:23 PM", "monday one"), Message(monday + 45, "Bob Jones", "2:24 PM", "monday two"),
            Message(thursday, "Alice Smith", "9:05 AM", "thursday one"), Message(thursday + 60, "Bob Jones", "9:06 AM", "thursday two"),
            Message(latest, "Alice Smith", "4:41 PM", "latest one"), Message(latest + 60, "Bob Jones", "4:42 PM", "latest two"),
        ]
    }

    @Test func aChannelHasEachDayAboveItsMessages() throws {
        let (monday, thursday) = (try Self.moment("2026-12-14T14:23:20-08:00"), try Self.moment("2026-12-17T09:05:10-08:00"))
        let latest = try Self.moment("2026-12-21T16:41:30-08:00")
        let tree = Self.channel([
            [Message(monday, "Alice Smith", "2:23 PM", "hi"), Message(monday + 45, nil, "2:24", "is the draft ready?")],
            [Message(thursday, "Bob Jones", "9:05 AM", "yes, it's in the folder")],
            [Message(latest, "Alice Smith", "4:41 PM", "thanks")],
        ])
        let lines = try #require(try Self.read(tree))
        #expect(lines == [Self.day(monday), "Alice Smith 2:23 PM hi", "2:24 is the draft ready?",
                          Self.day(thursday), "Bob Jones 9:05 AM yes, it's in the folder", Self.day(latest), "Alice Smith 4:41 PM thanks"])
        let context = FrontContext(app: "Slack", source: .conversation(name: nil, messages: lines))
        #expect(context.text(limit: ReplyContext.Limits.message) == lines.joined(separator: "\n"), "the AI gets other lines")
    }

    @Test func aReadConversationsDayEndsAtTheUsersMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let midnight = calendar.startOfDay(for: try Self.moment("2026-12-17T12:00:00Z"))
        let late = Message(midnight - 60, "Alice Smith", "11:59 PM", "good night")
        let early = Message(midnight + 60, "Bob Jones", "12:01 AM", "good morning")
        try #require(late.day != early.day, "premise: \(late.day)")
        let lines = try Self.read(Self.channel([[late], [early]]))
        #expect(lines == [late.day, late.line, early.day, early.line])
    }

    enum Stop: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case limit, deadline, unanswered
        var testDescription: String { rawValue }
    }

    @Test(arguments: Stop.allCases)
    func aReadingStoppedEarlyStartsWithTheDayOfTheOldestMessageRead(stop: Stop) throws {
        let messages = try Self.twoMessagesADay()
        var tree = Self.channel([messages])
        let clock = try #require(tree.nodes.indices.first { tree.nodes[$0].strings[kAXValueAttribute] == messages[3].clock })
        switch stop {
        case .limit: break
        case .deadline: tree.runOutOfTime(at: kAXRoleAttribute, of: clock)
        case .unanswered: tree.leaveUnanswered(kAXRoleAttribute, of: clock)
        }
        let lines = try Self.read(tree, characters: stop == .limit ? 60 : ReplyContext.Limits.message)
        #expect(lines == [messages[3].day, "thursday two", messages[4].day, messages[4].line, messages[5].line])
    }

    @Test func whereverAReadingStopsItStartsWithTheDayOfItsOldestMessage() throws {
        let messages = try Self.twoMessagesADay()
        let tree = Self.channel([messages])
        var stops: Set<String> = [], wrong: [String] = []
        for limit in 1...160 {
            for (characters, elements) in [(limit, 6000), (ReplyContext.Limits.message, conversationNameElements + limit)] {
                guard let lines = try Self.read(tree, characters: characters, elements: elements) else { continue }
                let oldest = messages.first { message in lines.contains { $0.contains(message.text) } }
                stops.insert(oldest?.text ?? "nothing")
                if lines.first != oldest?.day { wrong.append("\(characters) characters, \(elements) elements: \(lines)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) readings, the first: \(wrong.prefix(3))")
        #expect(stops == Set(messages.map(\.text)), "premise: no reading stopped at some message: \(stops.sorted())")
    }

    @Test(arguments: [false, true])
    func aThreadPaneHasTheDaysOfItsOwnMessages(composerInList: Bool) throws {
        let messages = try Self.twoMessagesADay()
        let elsewhere = Message(try Self.moment("2026-12-19T11:07:00-08:00"), "Carol White", "11:07 AM", "in the channel")
        let thread = [messages[0], messages[3], messages[4], messages[5]]
        let lines = try Self.read(Self.thread(thread, beside: [elsewhere], composerInList: composerInList))
        #expect(lines == [messages[0].day, messages[0].line, messages[3].day, messages[3].line,
                          messages[4].day, messages[4].line, messages[5].line])
    }

    @Test func aMessageLeftOutOfAThreadGivesNoDay() throws {
        let messages = try Self.twoMessagesADay()
        var tree = Self.thread([messages[2], messages[3], messages[4]], beside: [], composerInList: true)
        let clock = try #require(tree.nodes.indices.first { tree.nodes[$0].strings[kAXValueAttribute] == messages[3].clock })
        tree.leaveUnanswered(kAXRoleAttribute, of: clock)
        let lines = try Self.read(tree)
        #expect(lines == [messages[4].day, messages[4].line])
    }

    @Test(arguments: [false, true], [nil, "msg-", "D00EXAMPLE"] as [String?])
    func aListWhoseRowsTellNoTimeIsReadAsBefore(native: Bool, prefix: String?) throws {
        let messages = ["hi", "hello", "see you at ten"].enumerated().map { index, text in
            Message(id: prefix.map { "\($0)\(index)" }, "Alice Smith", "2:2\(index) PM", text)
        }
        let tree = Self.pane(native: native) { page in
            for message in messages { page.add(message) }
        }
        let lines = try Self.read(tree)
        #expect(lines == ["Alice Smith 2:20 PM hi", "Alice Smith 2:21 PM hello", "Alice Smith 2:22 PM see you at ten"])
    }

    @Test func aRowWithNoBelievableTimeIsReadUnderTheDayAboveIt() throws {
        let timed = try Self.twoMessagesADay()
        let untimed = ["message-list_999900000.000100", "message-list_1700000000000.000100", "message-list_99999999999999999999.000100"]
            .enumerated().map { index, id in Message(id: id, "Carol White", "3:0\(index) PM", "no time \(index)") }
        let monday = [timed[0]] + untimed + [timed[1]]
        let tree = Self.pane { page in
            for message in monday + [timed[2]] { page.add(message) }
        }
        let expected: [String] = [timed[0].day] + monday.map(\.line) + [timed[2].day, timed[2].line]
        let lines = try Self.read(tree)
        #expect(lines == expected)
    }
}
