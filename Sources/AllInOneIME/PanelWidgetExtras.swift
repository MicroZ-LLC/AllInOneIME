import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

// The widgets' other cards (`PanelWidgetsView`): this week's stats, autocomplete's switch, and B's column of the Mac's
// own (`SystemColumn`).

/// This week's stats: the count big, its unit, the change from last week, and the days so far as a sparkline; a click
/// opens Settings → This Week, as the list's row does.
struct WeekWidget: View {
    @ObservedObject var panel: FloatingPanel
    let row: WeekStatsMenuBar.Row

    var body: some View {
        let text = WeekStatsText(WeekStatsShared.store.stats.snapshot(for: .current), language: UIText.language)
        let days = text.week.days.filter { !$0.isFuture }.map { Double($0.commandCount) }
        Button { panel.click { panel.sources.openWeekStats() } } label: {
            WidgetCard(title: WeekStatsText.sidebarTitle(language: UIText.language), icon: CommandIcons.icon(for: .stats)) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: text.count).font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(text.countUnit).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if let percent = row.percent { trend(percent) }
                    Sparkline(values: days, color: .accentColor).frame(height: 30).padding(.top, 8)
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

// MARK: - B: the Mac's own

/// Sample readings for B's widgets: a design only, nothing of the Mac is read. Live, each needs its own code: the CPU
/// and memory `host_statistics64` sampled on a timer, the battery IOKit's power sources (`IOPSCopyPowerSourcesInfo`).
struct PanelSystemSample {
    /// The last minute's samples, oldest first, 0…1; the last one is now.
    var cpu: [Double]
    var memory: [Double]
    var battery: Double

    static let design = PanelSystemSample(
        cpu: [0.18, 0.26, 0.21, 0.34, 0.29, 0.17, 0.22, 0.31, 0.19, 0.25, 0.2, 0.23],
        memory: [0.61, 0.62, 0.62, 0.64, 0.66, 0.65, 0.65, 0.67, 0.68, 0.67, 0.68, 0.68],
        battery: 0.82)
}

/// B's column: the date and a big clock, the CPU, memory and battery rings, the CPU and memory sparklines.
struct SystemColumn: View {
    static let width: CGFloat = 210
    let now: Date
    var sample = PanelSystemSample.design

    var body: some View {
        VStack(spacing: PanelWidgetsView.gap) {
            // As tall as the cards beside it leave room for, up to a point: past it, the column ends before the grid.
            ClockWidget(now: now).frame(maxHeight: 260).layoutPriority(1)
            RingsWidget(sample: sample)
            HStack(spacing: PanelWidgetsView.gap) {
                SparkWidget(name: "CPU", values: sample.cpu, color: .blue)
                SparkWidget(name: "MEM", values: sample.memory, color: .purple)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// The date, and the time big (the panel's `now`: live, it would need a timer on the minute).
struct ClockWidget: View {
    let now: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let locale = Locale(identifier: UIText.language)
        VStack(alignment: .leading, spacing: 0) {
            Text(now.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).locale(locale)))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            Text(now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "en_GB"))))
                .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 10)
            WeekStrip(now: now).accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard(scheme)
        .accessibilityElement(children: .combine)
    }
}

/// This week's days under the clock, today in a circle of the accent color.
struct WeekStrip: View {
    let now: Date

    var body: some View {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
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

/// CPU, memory and battery as rings, the percent inside.
struct RingsWidget: View {
    let sample: PanelSystemSample
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            RingGauge(label: Text(verbatim: "CPU"), value: sample.cpu.last ?? 0, color: .blue)
            Spacer(minLength: 0)
            RingGauge(label: Text(verbatim: "MEM"), value: sample.memory.last ?? 0, color: .purple)
            Spacer(minLength: 0)
            RingGauge(label: Text(Image(systemName: "battery.75percent")), value: sample.battery, color: .green)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .widgetCard(scheme)
    }
}

struct RingGauge: View {
    let label: Text
    let value: Double
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            label.font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(color.opacity(0.2), lineWidth: 5)
                Circle().trim(from: 0, to: value)
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: "\(Int((value * 100).rounded()))%").font(.system(size: 11.5, weight: .bold, design: .rounded))
            }
            .frame(width: 46, height: 46)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A reading's name and its value now, over its last minute as a sparkline.
struct SparkWidget: View {
    let name: String
    let values: [Double]
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 2)
                Text(verbatim: "\(Int(((values.last ?? 0) * 100).rounded()))%")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
            }
            Sparkline(values: values, color: color).frame(height: 20)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard(scheme, radius: 14)
        .accessibilityElement(children: .combine)
    }
}

/// A line through `values` (lowest at the bottom, highest at the top) over a wash of its color, the last point marked.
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

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else {
            return values.isEmpty ? [] : [CGPoint(x: size.width, y: size.height / 2)]
        }
        let span = max(high - low, 0.0001)
        let inset: CGFloat = 3  // the last point's mark stays inside
        return values.enumerated().map { index, value in
            CGPoint(x: inset + (size.width - 2 * inset) * CGFloat(index) / CGFloat(values.count - 1),
                    y: inset + (size.height - 2 * inset) * CGFloat(1 - (value - low) / span))
        }
    }
}
