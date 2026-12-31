import Foundation
import Testing

struct HolidayCalendarsTests {
    static let output = Result { try SettingsOffMainTests.run("holidays") }

    private func expect(_ line: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let lines = try Self.output.get().split(separator: "\n").map(String.init)
        #expect(lines.contains(line), "\(lines)", sourceLocation: sourceLocation)
        #expect(lines.last == "DONE", "\(lines)", sourceLocation: sourceLocation)
    }

    @Test func nothingIsReadOrAskedWhileTheSwitchIsOff() throws { try expect("OFF reads=0 asks=0 holidays=false") }

    @Test func turnedOnItReadsAndTurnedOffItForgets() throws {
        try expect("ON reads=1 holidays=true calendars=2")
        try expect("OFFAGAIN reads=1 holidays=false calendars=0")
    }

    @Test func aReadThatEndsAfterTheSwitchWentOffIsThrownAway() throws { try expect("LATE holidays=false calendars=0 chosen=false") }

    @Test func aSettingChangedElsewhereIsFollowedAndNothingIsReadWithAutocompleteOff() throws {
        try expect("OUTSIDE on=1/true same=1/true autocompleteOff=1/false back=2/true off=2/false")
    }

    @Test func aChangeDuringAReadIsReadAfterIt() throws { try expect("DURING reads=2 holidays=true") }

    @Test func refusedPermissionLeavesTheSwitchOffAndSaysWhereToAllowIt() throws {
        try expect("REFUSED asks=1 on=false told=true calendars=false")
    }

    @Test func allowedItTurnsOnAndListsTheCalendars() throws { try expect("ALLOWED asks=1 on=true told=false calendars=true none=false") }

    @Test func aCalendarTurnedOnOrOffIsKept() throws { try expect("TICKS school=true holidays=false") }

    @Test func withoutAHolidayCalendarItSaysHowToMakeOne() throws { try expect("ALLOWED asks=1 on=true told=false calendars=true none=true") }

    @Test func afterAChangeNothingIsAnsweredUntilTheCalendarsAreReadAgain() throws {
        try expect("UNTICKED before=true during=false after=true changed=false read=true")
    }

    @Test func onlyTheCalendarsTurnedOnAreAskedForTheirEvents() throws {
        try expect("ASKED unchosen=US Holidays none=nothing chosen=School,US Holidays off=nothing listed=School,US Holidays")
    }

    @Test func signedOutNothingIsRead() throws { try expect("SIGNEDOUT before=true after=false reads=1") }

    @Test func allowedWithTheSwitchAlreadyOnItReadsAtOnce() throws { try expect("GRANTED before=false after=true") }

    @Test func aDayAfterTheLastReadTheNextAnswerReadsAgain() throws { try expect("DAYS sameDay=1 later=2 again=2 holidays=true") }

    @Test func permissionTakenAwayLeavesTheSwitchOnForTheUserToTurnOff() throws {
        try expect("REVOKED on=true holidays=false off=true allowedAgain=false")
    }

    @Test func refusedAfterThePermissionWasResetTheSwitchStaysOff() throws { try expect("RESET before=false on=false kept=false told=denied") }

    @Test func lookingAtSettingsFollowsTheSettingsFileNotAnOlderCopy() throws { try expect("STALE holidays=false") }

    static let childSource = #"""

        final class FakeCalendars: @unchecked Sendable {
            private let lock = NSLock()
            private var (allowed, delay, reads, asks, chosen) = (true, TimeInterval(0), 0, 0, false)
            private let calendars: [HolidayCalendar], refusal: HolidayCalendarAccess
            init(allowed: Bool = true, refusal: HolidayCalendarAccess = .denied, delay: TimeInterval = 0, _ titles: [String] = ["US Holidays", "School"]) {
                self.refusal = refusal
                (self.allowed, self.delay) = (allowed, delay)
                calendars = titles.map { HolidayCalendar(id: $0, title: $0) }
            }

            func allow(_ now: Bool = true) { lock.withLock { allowed = now } }

            var readWithTheSwitchOn: Bool { lock.withLock { chosen } }

            var count: (reads: Int, asks: Int) { lock.withLock { (reads, asks) } }

            var reader: HolidayCalendarReader {
                HolidayCalendarReader(ask: { [self] in
                    lock.withLock { asks += 1 }
                    return lock.withLock { allowed }
                }, read: { [self] config, now in
                    lock.withLock { reads += 1 }
                    try? await Task.sleep(for: .seconds(delay))
                    lock.withLock { chosen = config().readsHolidays }
                    guard lock.withLock({ allowed }) else { return HolidayCalendarReading(access: refusal) }
                    let day = CalendarHolidays.Entry(calendar: "US Holidays", title: "Juneteenth", from: now, through: now, timeZone: .gmt)
                    return HolidayCalendarReading(access: .allowed, calendars: calendars, holidays: CalendarHolidays([day]))
                })
            }
        }

        struct HolidayPlace: View {
            let model: SettingsModel, holidays: HolidayCalendars
            var body: some View { Form { HolidayCalendarRows(model: model, holidays: holidays) }.formStyle(.grouped) }
        }

        @MainActor
        enum HolidayCalendarsChild {
            static let pump = SettingsOffMainChild.pump, say = SettingsOffMainChild.say

            static func run(_ model: SettingsModel) {
                _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
                AutocompleteSwitch.cloudState = { Autocomplete.CloudState() }
                model.config.turnAutocomplete(true)
                following(model)
                outside(model)
                asked()
                signedOut(model)
                late(model)
                during(model)
                unticked(model)
                granted(model)
                days(model)
                showRows(model, FakeCalendars(allowed: false), "REFUSED", none: false)
                let shown = showRows(model, FakeCalendars(), "ALLOWED")
                let (holidays, school) = (HolidayCalendar(id: "US Holidays", title: "US Holidays"), HolidayCalendar(id: "School", title: "School"))
                shown.reads(holidays).wrappedValue = false
                shown.reads(school).wrappedValue = true
                pump(0.5)
                let kept = try? Config.load(from: Config.defaultURL)
                say("TICKS school=\(kept?.readsHolidays(from: school) == true) holidays=\(kept?.readsHolidays(from: holidays) == true)")
                revoked(model)
                reset(model)
                stale(model)
                showRows(model, FakeCalendars(["Birthdays of friends"]), "ALLOWED")
            }

            static func fresh(_ fake: FakeCalendars, _ model: SettingsModel) -> HolidayCalendars {
                HolidayCalendars(reader: fake.reader, config: { model.config })
            }

            static func following(_ model: SettingsModel) {
                let fake = FakeCalendars(), made = fresh(fake, model)
                model.config.calendarHolidays = false
                made.followConfig()
                pump(0.3)
                say("OFF reads=\(fake.count.reads) asks=\(fake.count.asks) holidays=\(made.holidays != nil)")
                model.config.calendarHolidays = true
                made.followConfig()
                pump(0.5)
                say("ON reads=\(fake.count.reads) holidays=\(made.holidays != nil) calendars=\(made.calendars?.count ?? 0)")
                model.config.calendarHolidays = false
                made.followConfig()
                pump(0.3)
                say("OFFAGAIN reads=\(fake.count.reads) holidays=\(made.holidays != nil) calendars=\(made.calendars?.count ?? 0)")
            }

            static func outside(_ model: SettingsModel) {
                let fake = FakeCalendars(), made = fresh(fake, model)
                func follows(_ change: () -> Void) -> String {
                    change()
                    made.followConfig()
                    pump(0.4)
                    return "\(fake.count.reads)/\(made.holidays != nil)"
                }
                let on = follows { model.config.calendarHolidays = true }, same = follows { model.config.typeOutMistakes.toggle() }
                let off = follows { model.config.turnAutocomplete(false) }, back = follows { model.config.turnAutocomplete(true) }
                let gone = follows { model.config.calendarHolidays = false }
                say("OUTSIDE on=\(on) same=\(same) autocompleteOff=\(off) back=\(back) off=\(gone)")
                model.config.typeOutMistakes.toggle()
            }

            static func asked() {
                let subscribed = ["US Holidays", "School"].map { HolidayCalendar(id: $0, title: $0) }
                var config = Config.default, listed = ""
                config.calendarHolidays = true
                func asks(_ chosen: [String: Bool]) -> String {
                    config.holidayCalendars = chosen
                    var asked: [String] = []
                    let read = HolidayCalendarReading(config, subscribed: subscribed) { calendars in
                        asked += calendars.map(\.title)
                        return []
                    }
                    listed = read.calendars.map(\.title).joined(separator: ",")
                    return asked.isEmpty ? "nothing" : asked.sorted().joined(separator: ",")
                }
                let (unchosen, none, chosen) = (asks([:]), asks(["US Holidays": false]), asks(["School": true]))
                config.calendarHolidays = false
                say("ASKED unchosen=\(unchosen) none=\(none) chosen=\(chosen) off=\(asks([:])) listed=\(listed)")
            }

            static func signedOut(_ model: SettingsModel) {
                let cloudState = AutocompleteSwitch.cloudState
                model.config.calendarHolidays = true
                model.save()
                AutocompleteSwitch.lookUp(LiveConfig.current)
                pump(1)
                let fake = FakeCalendars(), made = fresh(fake, model)
                made.followConfig()
                pump(0.5)
                let before = made.holidays != nil
                AutocompleteSwitch.cloudState = { Autocomplete.CloudState(signedOut: true) }
                made.refreshIfOn()
                pump(0.5)
                say("SIGNEDOUT before=\(before) after=\(made.holidays != nil) reads=\(fake.count.reads)")
                AutocompleteSwitch.cloudState = cloudState
            }

            static func late(_ model: SettingsModel) {
                let fake = FakeCalendars(delay: 0.5), made = fresh(fake, model)
                model.config.calendarHolidays = true
                made.followConfig()
                pump(0.1)
                model.config.calendarHolidays = false
                made.followConfig()
                pump(1)
                say("LATE holidays=\(made.holidays != nil) calendars=\(made.calendars?.count ?? 0) chosen=\(fake.readWithTheSwitchOn)")
            }

            static func during(_ model: SettingsModel) {
                let fake = FakeCalendars(delay: 0.3), made = fresh(fake, model)
                model.config.calendarHolidays = true
                made.followConfig()
                for _ in 0..<3 {
                    made.refreshIfOn()
                    pump(0.05)
                }
                pump(1.5)
                say("DURING reads=\(fake.count.reads) holidays=\(made.holidays != nil)")
            }

            static func unticked(_ model: SettingsModel) {
                let made = fresh(FakeCalendars(delay: 0.5), model)
                model.config.calendarHolidays = true
                made.followConfig()
                pump(1)
                let before = made.holidays != nil
                model.config.holidayCalendars = ["School": false]
                made.followConfig()
                let during = made.holidays != nil
                pump(1)
                let after = made.holidays != nil
                made.calendarsChanged()
                let changed = made.holidays != nil
                pump(1)
                say("UNTICKED before=\(before) during=\(during) after=\(after) changed=\(changed) read=\(made.holidays != nil)")
                model.config.holidayCalendars = [:]
            }

            static func granted(_ model: SettingsModel) {
                let fake = FakeCalendars(allowed: false), made = fresh(fake, model)
                model.config.calendarHolidays = true
                made.followConfig()
                pump(0.5)
                let before = made.holidays != nil
                fake.allow()
                Task { _ = await made.ask() }
                pump(0.5)
                say("GRANTED before=\(before) after=\(made.holidays != nil)")
            }

            static var today = Date()

            static func days(_ model: SettingsModel) {
                let fake = FakeCalendars(), start = Date()
                today = start
                let made = HolidayCalendars(reader: fake.reader, config: { model.config }, now: { today })
                func reads(after hours: Double) -> Int {
                    today = start + hours * 3600
                    _ = made.holidaysToAnswerWith()
                    pump(0.4)
                    return fake.count.reads
                }
                model.config.calendarHolidays = true
                made.followConfig()
                pump(0.5)
                let (sameDay, later, again) = (reads(after: 5), reads(after: 30), reads(after: 31))
                say("DAYS sameDay=\(sameDay) later=\(later) again=\(again) holidays=\(made.holidays != nil)")
            }

            static func revoked(_ model: SettingsModel) {
                let fake = FakeCalendars(), rows = showRows(model, fake, "ALLOWED")
                fake.allow(false)
                rows.look()
                pump(0.5)
                let (on, holidays) = (rows.on, rows.holidays.holidays != nil)
                rows.turn(false)
                fake.allow()
                rows.look()
                pump(0.5)
                say("REVOKED on=\(on) holidays=\(holidays) off=\(!model.config.calendarHolidays) allowedAgain=\(rows.holidays.holidays != nil)")
            }

            static func reset(_ model: SettingsModel) {
                let made = fresh(FakeCalendars(allowed: false, refusal: .notDetermined), model), rows = HolidayCalendarRows(model: model, holidays: made)
                model.config.calendarHolidays = true
                made.followConfig()
                pump(0.5)
                let before = rows.on
                rows.turn(true)
                pump(0.5)
                say("RESET before=\(before) on=\(rows.on) kept=\(model.config.calendarHolidays) told=\(made.access.map { "\($0)" } ?? "nothing")")
            }

            static func stale(_ model: SettingsModel) {
                var file = model.config
                file.calendarHolidays = false
                let made = HolidayCalendars(reader: FakeCalendars().reader, config: { [file] in file })
                model.config.calendarHolidays = true
                made.followConfig()
                HolidayCalendarRows(model: model, holidays: made).look()
                pump(0.5)
                say("STALE holidays=\(made.holidays != nil)")
            }

            @discardableResult
            static func showRows(_ model: SettingsModel, _ fake: FakeCalendars, _ name: String, none: Bool = true) -> HolidayCalendarRows {
                model.config.calendarHolidays = false
                model.save()
                let made = fresh(fake, model), rows = HolidayCalendarRows(model: model, holidays: made)
                let size = NSSize(width: 640, height: 480)
                let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless],
                                      backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.alphaValue = 0
                window.contentView = NSHostingView(rootView: HolidayPlace(model: model, holidays: made).frame(width: size.width, height: size.height))
                window.contentView?.layoutSubtreeIfNeeded()
                pump(0.3)
                rows.turn(true)
                pump(1)
                let words = SignOutOfflineChild.nodes(window).flatMap(SignOutOfflineChild.words)
                let shows = { (text: String) in words.contains { $0.contains(text) } }
                say("\(name) asks=\(fake.count.asks) on=\(model.config.calendarHolidays) told=\(shows(tr("打开系统设置", "Open System Settings"))) "
                    + "calendars=\(made.calendars?.contains { shows($0.title) } == true)" + (none ? " none=\(shows(tr("打开「日历」", "Open Calendar")))" : ""))
                window.contentView = nil
                return rows
            }
        }
        """#
}
