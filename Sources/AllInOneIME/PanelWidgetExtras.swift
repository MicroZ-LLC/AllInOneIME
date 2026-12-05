import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

// The panel's other cards (`FloatingPanelView`): this week's stats (with its sparkline) and autocomplete's switch.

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
