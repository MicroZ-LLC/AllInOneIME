import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

// The panel's other cards (`FloatingPanelView`): this week's stats, autocomplete's switch, and the clock's column
// (`ClockColumn`).

/// This week's stats: the count big, its unit, the change from last week, and the days so far as a sparkline; a click
/// opens Settings → This Week. All of it from its row (`DashboardSources.weekStats`), never the stats store.
struct WeekWidget: View {
    @ObservedObject var panel: FloatingPanel
    let row: WeekStatsMenuBar.Row

    var body: some View {
        Button { panel.click { panel.sources.openWeekStats() } } label: {
            WidgetCard(title: WeekStatsText.sidebarTitle(language: UIText.language), icon: CommandIcons.icon(for: .stats)) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: row.count).font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(verbatim: row.unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if let percent = row.percent { trend(percent) }
                    Sparkline(values: row.days.map(Double.init), color: .accentColor).frame(height: 30).padding(.top, 8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(WeekStatsText.pageTitle(language: UIText.language))
    }

    private func trend(_ percent: String) -> some View {
        HStack(spacing: 2) {
            if let trend = row.trend, trend != .same {
                Image(systemName: trend == .up ? "arrow.up" : "arrow.down").font(.system(size: 9, weight: .bold))
            }
            Text(percent).font(.system(size: 11, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
    }
}

/// Autocomplete's switch at the top right, its name under it (the whole width: a long one wraps between words), then
/// the model it asks, where the text goes and what was counted of it.
struct AutocompleteWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme
    private static let icon = CandidateView.Icon(symbol: "text.cursor", color: .systemIndigo)

    var body: some View {
        let title = tr("续写（Beta）", "Autocomplete (Beta)")
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                IconView(icon: Self.icon, size: 18)
                Spacer(minLength: 4)
                Toggle(title, isOn: Binding(get: { panel.autocomplete }, set: { on in panel.click { panel.setAutocomplete(on) } }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                    // Off limits where it can't run (a CLI chosen, no faster AI) or while what it asks isn't looked at yet.
                    .disabled(!panel.autocompleteAvailable)
            }
            Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 3) {
                if let model = panel.autocompleteModel {
                    Text(tr("模型：\(model)", "Model: \(model)")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
                // Where the text goes; with no model, why it can't run (orange, as in Settings).
                if let destination = panel.autocompleteDestination {
                    Text(destination).font(.system(size: 11))
                        .foregroundStyle(panel.autocompleteModel == nil ? Color.orange : Color.secondary)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                Text(panel.autocompleteSummary ?? tr("停一下，光标后出现灰字，按 Tab 接受", "Pause, and the rest of the sentence shows in gray after the caret; Tab takes it"))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard(scheme)
    }
}


// MARK: - The clock

/// The right column: the clock's card alone (`ClockWidget`), as tall as the cards beside it, as `PanelClock` reads the
/// time while the panel is down. It observes the clock itself, so only it is drawn again on each new minute.
struct ClockColumn: View {
    static let width: CGFloat = 210
    @ObservedObject var clock: PanelClock

    var body: some View {
        ClockWidget(date: clock.date)
    }
}

/// The date, the time big (with the 12- or 24-hour clock, as the Mac shows times), and this week's days under it, all
/// in the card's middle: a taller card leaves even room above and below, never a block of blank between the clock and
/// the days. Given `roomyHeight` or more (the column beside a panel with more listed), the hours and the minutes are
/// drawn on two lines, larger: the card, alone in its column, never looks empty.
struct ClockWidget: View {
    let date: Date
    @Environment(\.colorScheme) private var scheme

    static let roomyHeight: CGFloat = 400

    /// The time as shown (`time`): its digits ("9:41"), its "AM" or "PM" (none with the 24-hour clock), and whether that
    /// goes first.
    typealias Time = (digits: String, period: String?, periodFirst: Bool)

    var body: some View {
        // The compact face sizes the card (the cards beside it set the panel's height, never the clock); the face drawn
        // is the one for the height the card is given.
        face(roomy: false).hidden().accessibilityHidden(true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                GeometryReader { proxy in
                    face(roomy: proxy.size.height >= Self.roomyHeight)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                }
            }
            .widgetCard(scheme)
            .accessibilityElement(children: .combine)
    }

    private func face(roomy: Bool) -> some View {
        let locale = Locale(identifier: UIText.language)
        let time = Self.time(date, clock24: UIText.clock24 ?? ReminderDraft.systemUses24HourClock, language: UIText.language)
        return VStack(alignment: .leading, spacing: 0) {
            Text(date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).locale(locale)))
                .font(.system(size: roomy ? 17 : 15, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            if roomy { stacked(time) } else { line(time) }
            WeekStrip(now: date).padding(.top, 14).accessibilityHidden(true)
        }
        .padding(14)
    }

    /// "9:41 AM" on one line.
    private func line(_ time: Time) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if time.periodFirst, let period = time.period { periodText(period, size: 18) }
            Text(verbatim: time.digits)
                .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
            if !time.periodFirst, let period = time.period { periodText(period, size: 18) }
        }
    }

    /// The hours over the minutes, close together, "AM" or "PM" after the minutes (before the hours where the language
    /// puts it first: 「上午」); said as one time.
    private func stacked(_ time: Time) -> some View {
        let parts = time.digits.split(separator: ":").map(String.init)
        let spoken = time.period.map { time.periodFirst ? "\($0) \(time.digits)" : "\(time.digits) \($0)" } ?? time.digits
        let size: CGFloat = 112
        let font = Font.system(size: size, weight: .bold, design: .rounded).monospacedDigit()
        // Lines as close as the digits allow (a line's height is mostly above and below them), and less of that room
        // above the hours and below the minutes.
        return VStack(alignment: .leading, spacing: -0.36 * size) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if time.periodFirst, let period = time.period { periodText(period, size: 22) }
                Text(verbatim: parts.first ?? time.digits).font(font).lineLimit(1).minimumScaleFactor(0.5)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: parts.dropFirst().first ?? "").font(font).lineLimit(1).minimumScaleFactor(0.5)
                if !time.periodFirst, let period = time.period { periodText(period, size: 22) }
            }
        }
        .padding(.vertical, -0.12 * size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private func periodText(_ period: String, size: CGFloat) -> some View {
        Text(verbatim: period).font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            .lineLimit(1).fixedSize()
    }

    /// The time as the panel's reminders show times (`ReminderDraft.clock`): with the 24-hour clock "09:41", else "9:41"
    /// and its "AM" or "PM" in `language` (「上午」, 「下午」, before it where the language puts it first).
    static func time(_ date: Date, clock24: Bool, language: String, calendar: Calendar = .current) -> Time {
        let hour = calendar.component(.hour, from: date), minute = calendar.component(.minute, from: date)
        if clock24 { return (String(format: "%02d:%02d", hour, minute), nil, false) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language)
        // "h:mm a" in English, "ah:mm" in Chinese, "aK:mm" in Japanese: where its AM/PM goes.
        let pattern = DateFormatter.dateFormat(fromTemplate: "hma", options: 0, locale: formatter.locale) ?? "h:mm a"
        let end = pattern.endIndex
        let periodFirst = (pattern.firstIndex(of: "a") ?? end) < (pattern.firstIndex { "hK".contains($0) } ?? end)
        let period = hour < 12 ? formatter.amSymbol : formatter.pmSymbol
        return (String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, minute), period, periodFirst)
    }
}

/// This week's days under the clock, today in a circle of the accent color: the week the 本周 card counts, from the
/// system's first weekday (`days`).
struct WeekStrip: View {
    let now: Date

    /// The seven days of `now`'s week, each at its start, from `calendar`'s first weekday on, as `WeekStats` cuts the
    /// week (whose calendar has the system's first weekday).
    static func days(now: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let back = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - back, to: today).map(calendar.startOfDay) }
    }

    var body: some View {
        let calendar = Calendar.current
        let days = Self.days(now: now, calendar: calendar)
        let symbols = DateFormatter.veryShortWeekdays(in: Locale(identifier: UIText.language))
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let today = calendar.isDate(day, inSameDayAs: now)
                VStack(spacing: 4) {
                    Text(verbatim: symbols[(calendar.component(.weekday, from: day) - 1) % symbols.count])
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    Text(verbatim: "\(calendar.component(.day, from: day))")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(today ? Color.white : Color.primary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(today ? Color.accentColor : Color.clear))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private extension DateFormatter {
    /// "日", "一" … or "S", "M" …: Sunday first, as `Calendar.Component.weekday` counts.
    static func veryShortWeekdays(in locale: Locale) -> [String] {
        let formatter = DateFormatter()
        formatter.locale = locale
        return formatter.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
    }
}

/// A line through `values` (lowest at the bottom, highest at the top) over a wash of its color, the last point marked:
/// This Week's days so far (`WeekWidget`).
struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let points = Self.points(values, in: proxy.size)
            ZStack(alignment: .topLeading) {
                Path { path in
                    guard let first = points.first, let last = points.last else { return }
                    path.move(to: CGPoint(x: first.x, y: proxy.size.height))
                    points.forEach { path.addLine(to: $0) }
                    path.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [color.opacity(0.3), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { path in path.addLines(points) }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                if let last = points.last {
                    Circle().fill(color).frame(width: 5, height: 5).position(last)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Where `values` go in `size`; values all the same are drawn across the middle.
    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else {
            return values.isEmpty ? [] : [CGPoint(x: size.width - 3, y: size.height / 2)]
        }
        let span = max(high - low, 0.0001)
        let bottom = low - (span - (high - low)) / 2
        let inset: CGFloat = 3  // the last point's mark stays inside
        return values.enumerated().map { index, value in
            CGPoint(x: inset + (size.width - 2 * inset) * CGFloat(index) / CGFloat(values.count - 1),
                    y: inset + (size.height - 2 * inset) * CGFloat(1 - (value - bottom) / span))
        }
    }
}
