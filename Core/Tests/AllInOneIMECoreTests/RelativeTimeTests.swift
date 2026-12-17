import Foundation
import Testing
@testable import AllInOneIMECore

/// How long ago, the two ways the interface says it (`RelativeTime`), in Simplified Chinese and English.
struct RelativeTimeTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func ago(_ seconds: TimeInterval, _ language: String, _ style: RelativeTime.Style) -> String {
        RelativeTime.ago(t0, now: t0 + seconds, language: language, style: style)
    }

    /// The one format, the panels' and the settings': minutes, hours, days.
    @Test func short() {
        let cases: [(TimeInterval, String, String)] = [
            (-30, "刚刚", "just now"), (59, "刚刚", "just now"), (60, "1 分钟前", "1 min ago"),
            (25 * 60, "25 分钟前", "25 min ago"), (3599, "59 分钟前", "59 min ago"), (3600, "1 小时前", "1 hr ago"),
            (2 * 3600 + 59 * 60, "2 小时前", "2 hr ago"), (86_399, "23 小时前", "23 hr ago"),
            (86_400, "1 天前", "1 day ago"), (3 * 86_400 + 5, "3 天前", "3 days ago"),
        ]
        for (seconds, chinese, english) in cases {
            #expect(ago(seconds, "zh-Hans", .short) == chinese && ago(seconds, "en", .short) == english, "\(seconds) s")
        }
    }

    /// iCloud's last sync: within a day the same; after it the date.
    @Test func shortThenTheDate() {
        #expect([ago(-5, "en", .shortThenDate), ago(59, "en", .shortThenDate), ago(60, "en", .shortThenDate),
                 ago(3599, "en", .shortThenDate), ago(3600, "en", .shortThenDate), ago(86_399, "en", .shortThenDate)]
                == ["just now", "just now", "1 min ago", "59 min ago", "1 hr ago", "23 hr ago"])
        #expect(ago(3600, "zh-Hans", .shortThenDate) == "1 小时前")
        let day = ago(86_400, "en", .shortThenDate)
        #expect(day.contains("2027") && !day.contains("ago"), "\(day)")  // t0 is in January 2027
    }
}
