import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

// The panel's other cards (`FloatingPanelView`): this week's stats, autocomplete's switch, and the column of the Mac's
// own (`SystemColumn`).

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


// MARK: - The Mac's own

/// The right column: the date and a big clock over this week's days, the CPU, memory and battery rings, the CPU and
/// memory sparklines, as `SystemMetrics` and `PanelClock` read them while the panel is down. It observes them itself,
/// so only it is drawn again on each sample.
struct SystemColumn: View {
    static let width: CGFloat = 210
    @ObservedObject var metrics: SystemMetrics
    @ObservedObject var clock: PanelClock

    static var cpuName: String { tr("处理器", "CPU") }
    static var memoryName: String { tr("内存", "Memory") }

    var body: some View {
        VStack(spacing: FloatingPanelView.gap) {
            // The sparklines as tall as they're meant to be first, then what the cards beside leave goes to the clock's
            // card (the clock in its middle), up to a point; past that the column ends before the cards do.
            ClockWidget(date: clock.date).frame(maxHeight: ClockWidget.maxHeight).layoutPriority(1)
            RingsWidget(cpu: metrics.cpu, memory: metrics.memory, battery: metrics.battery)
            HStack(spacing: FloatingPanelView.gap) {
                SparkWidget(name: Self.cpuName, value: metrics.cpu, values: metrics.cpuHistory, color: .blue)
                SparkWidget(name: Self.memoryName, value: metrics.memory, values: metrics.memoryHistory, color: .purple)
            }
            .layoutPriority(2)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// "23%"; "–" before there's a value (the CPU's first two seconds).
    static func percent(_ value: Double?) -> String {
        value.map { "\(Int(($0 * 100).rounded()))%" } ?? "–"
    }
}

/// The date, the time big (with the 12- or 24-hour clock, as the Mac shows times), and this week's days under it, all
/// in the card's middle: a taller card leaves even room above and below, never a block of blank between the clock and
/// the days.
struct ClockWidget: View {
    static let maxHeight: CGFloat = 236
    let date: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let locale = Locale(identifier: UIText.language)
        let time = Self.time(date, clock24: UIText.clock24 ?? ReminderDraft.systemUses24HourClock, language: UIText.language)
        VStack(alignment: .leading, spacing: 0) {
            Text(date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).locale(locale)))
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if time.periodFirst, let period = time.period { periodText(period) }
                Text(verbatim: time.digits)
                    .font(.system(size: 58, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                if !time.periodFirst, let period = time.period { periodText(period) }
            }
            WeekStrip(now: date).padding(.top, 12).accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetCard(scheme)
        .accessibilityElement(children: .combine)
    }

    private func periodText(_ period: String) -> some View {
        Text(verbatim: period).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            .lineLimit(1).fixedSize()
    }

    /// The time as the panel's reminders show times (`ReminderDraft.clock`): with the 24-hour clock "09:41", else "9:41"
    /// and its "AM" or "PM" in `language` (「上午」, 「下午」, before it where the language puts it first).
    static func time(_ date: Date, clock24: Bool, language: String, calendar: Calendar = .current)
        -> (digits: String, period: String?, periodFirst: Bool) {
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
                VStack(spacing: 3) {
                    Text(verbatim: symbols[(calendar.component(.weekday, from: day) - 1) % symbols.count])
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    Text(verbatim: "\(calendar.component(.day, from: day))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(today ? Color.white : Color.primary)
                        .frame(width: 21, height: 21)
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

/// The CPU, the memory and, on a Mac with one, the battery as rings, the percent inside, spread evenly across the card:
/// two or three, the card as tall either way.
struct RingsWidget: View {
    enum Ring: Hashable { case cpu, memory, battery }

    let cpu: Double?
    let memory: Double?
    let battery: BatteryReading?
    @Environment(\.colorScheme) private var scheme

    /// The CPU and the memory always; the battery only with one (none on a Mac mini or an iMac).
    static func rings(battery: BatteryReading?) -> [Ring] {
        battery == nil ? [.cpu, .memory] : [.cpu, .memory, .battery]
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.rings(battery: battery), id: \.self) { ring in gauge(ring).frame(maxWidth: .infinity) }
        }
        .padding(.horizontal, 6).padding(.vertical, 12)
        .widgetCard(scheme)
    }

    @ViewBuilder
    private func gauge(_ ring: Ring) -> some View {
        switch ring {
        case .cpu:
            RingGauge(label: Text(SystemColumn.cpuName), value: cpu, color: .blue)
        case .memory:
            RingGauge(label: Text(SystemColumn.memoryName), value: memory, color: .purple)
        case .battery:
            let low = (battery?.fraction ?? 1) < 0.2 && battery?.charging == false
            RingGauge(label: Text(Image(systemName: Self.batterySymbol(battery)))
                        .accessibilityLabel(battery?.charging == true ? tr("电池，正在充电", "Battery, charging") : tr("电池", "Battery")),
                      value: battery?.fraction, color: low ? .red : .green)
        }
    }

    /// The battery as the menu bar draws it: a bolt while it charges, else about how full.
    static func batterySymbol(_ battery: BatteryReading?) -> String {
        guard let battery else { return "battery.0percent" }
        if battery.charging { return "battery.100percent.bolt" }
        switch battery.fraction {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

struct RingGauge: View {
    let label: Text
    let value: Double?
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            label.font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7).frame(height: 13)
            ZStack {
                Circle().stroke(color.opacity(0.2), lineWidth: 5)
                Circle().trim(from: 0, to: value ?? 0)
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: SystemColumn.percent(value)).font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: 46, height: 46)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A reading's name and its value now, over its last minute as a sparkline.
struct SparkWidget: View {
    let name: String
    let value: Double?
    let values: [Double]
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text(verbatim: SystemColumn.percent(value))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit()).lineLimit(1)
            }
            // A tenth of the whole at least, so a reading that barely moves draws a calm line, not a zigzag.
            Sparkline(values: values, color: color, minimumSpan: 0.1).frame(minHeight: 20, idealHeight: 44, maxHeight: 44)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .widgetCard(scheme, radius: 14)
        .accessibilityElement(children: .combine)
    }
}

/// A line through `values` (lowest at the bottom, highest at the top, over at least `minimumSpan`) over a wash of its
/// color, the last point marked.
struct Sparkline: View {
    let values: [Double]
    let color: Color
    var minimumSpan = 0.0001

    var body: some View {
        GeometryReader { proxy in
            let points = Self.points(values, in: proxy.size, minimumSpan: minimumSpan)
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

    /// Where `values` go in `size`; a range narrower than `minimumSpan` is drawn in the middle of one that wide.
    static func points(_ values: [Double], in size: CGSize, minimumSpan: Double = 0.0001) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else {
            return values.isEmpty ? [] : [CGPoint(x: size.width - 3, y: size.height / 2)]
        }
        let span = max(high - low, minimumSpan)
        let bottom = low - (span - (high - low)) / 2
        let inset: CGFloat = 3  // the last point's mark stays inside
        return values.enumerated().map { index, value in
            CGPoint(x: inset + (size.width - 2 * inset) * CGFloat(index) / CGFloat(values.count - 1),
                    y: inset + (size.height - 2 * inset) * CGFloat(1 - (value - bottom) / span))
        }
    }
}
