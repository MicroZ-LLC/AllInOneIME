import AllInOneIMECore
import Foundation

public enum WeekStatsMenuBar {
    public struct Row: Equatable, Sendable {
        public var title: String
        public var percent: String?
        public var trend: WeekStatsText.Trend?
        public var destination: SettingsPlace
        public var spoken: String
        public var count: String
        public var unit: String
        public var days: [Int]

        public init(
            title: String, percent: String?, trend: WeekStatsText.Trend?, destination: SettingsPlace, spoken: String,
            count: String, unit: String, days: [Int]
        ) {
            (self.title, self.percent, self.trend, self.destination, self.spoken) = (title, percent, trend, destination, spoken)
            (self.count, self.unit, self.days) = (count, unit, days)
        }
    }

    public static func row(stats: WeekStats, language: String) -> Row? {
        guard stats.hasCommands else { return nil }
        let text = WeekStatsText(stats.snapshot(for: .current), language: language)
        return Row(
            title: text.menuBarTitle, percent: text.comparisonPercent, trend: text.trend, destination: .weekStats,
            spoken: [text.menuBarTitle, text.atStatsComparison].compactMap { $0 }.joined(separator: ", "),
            count: text.count, unit: text.countUnit, days: text.week.days.filter { !$0.isFuture }.map(\.commandCount))
    }
}

public final class WeekStatsPagePreferences: @unchecked Sendable {
    private let defaults: UserDefaults
    static let hideOwnCommandNamesKey = "weekStats.hideOwnCommandNames"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var hideOwnCommandNames: Bool {
        get { defaults.bool(forKey: Self.hideOwnCommandNamesKey) }
        set { defaults.set(newValue, forKey: Self.hideOwnCommandNamesKey) }
    }
}
