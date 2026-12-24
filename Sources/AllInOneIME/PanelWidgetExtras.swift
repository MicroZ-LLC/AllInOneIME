import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct WeekWidget: View {
    @ObservedObject var panel: FloatingPanel
    let row: WeekStatsMenuBar.Row

    var body: some View {
        Button { panel.click { panel.sources.openWeekStats() } } label: {
            WidgetCard(title: WeekStatsText.sidebarTitle(language: UIText.language), icon: CommandIcons.icon(for: .stats)) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.panelQuiet)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: row.count).font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(verbatim: row.unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.panelQuiet).lineLimit(1)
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
        .foregroundStyle(Color.panelAccent)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
    }
}

struct AutocompleteWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme
    private static let icon = CandidateView.Icon(symbol: "text.cursor", color: .systemIndigo)

    static func withoutModel(_ destination: String, _ model: String?) -> String {
        guard let model, let provider = model.components(separatedBy: " · ").first, provider != model else { return destination }
        return destination.replacingOccurrences(of: model, with: provider)
    }

    var body: some View {
        let title = tr("续写（Beta）", "Autocomplete (Beta)")
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                IconView(icon: Self.icon, size: 18)
                Spacer(minLength: 4)
                Text(panel.autocomplete ? tr("开", "On") : tr("关", "Off")).font(.system(size: 11)).foregroundStyle(Color.panelQuiet)
                    .accessibilityHidden(true)
                Toggle(title, isOn: Binding(get: { panel.autocomplete }, set: { on in panel.click { panel.setAutocomplete(on) } }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                    .disabled(!panel.autocompleteAvailable)
            }
            Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2) {
                if let reason = panel.autocompleteReason {
                    Text(AutocompleteSwitch.words.reason(reason)).font(.system(size: 11)).foregroundStyle(Color.panelWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if panel.autocompleteReason == .signIn {
                    Button(tr("登录…", "Sign In…")) { panel.click { panel.setAutocomplete(true) } }.controlSize(.small)
                }
                if let model = panel.autocompleteModel, panel.autocompleteDestination?.contains(model) != true {
                    Text(tr("模型：\(model)", "Model: \(model)")).font(.system(size: 11)).foregroundStyle(Color.panelQuiet).lineLimit(2)
                }
                if let destination = panel.autocompleteDestination {
                    Text(Self.withoutModel(destination, panel.autocompleteModel)).font(.system(size: 11))
                        .foregroundStyle(Color.panelQuiet)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(panel.autocompleteModel ?? "")
                }
                if panel.autocompleteReason == nil {
                    Text(panel.autocompleteSummary ?? tr("停一下，光标后出现灰字，按 Tab 接受", "Pause, and the rest of the sentence shows in gray after the caret; Tab takes it"))
                        .font(.system(size: 11)).foregroundStyle(Color.panelQuiet).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard(scheme)
    }
}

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
            return values.isEmpty ? [] : [CGPoint(x: size.width - 3, y: size.height / 2)]
        }
        let span = max(high - low, 0.0001)
        let bottom = low - (span - (high - low)) / 2
        let inset: CGFloat = 3
        return values.enumerated().map { index, value in
            CGPoint(x: inset + (size.width - 2 * inset) * CGFloat(index) / CGFloat(values.count - 1),
                    y: inset + (size.height - 2 * inset) * CGFloat(1 - (value - bottom) / span))
        }
    }
}
