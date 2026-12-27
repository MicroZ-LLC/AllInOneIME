import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct WeekWidget: View {
    @ObservedObject var panel: FloatingPanel
    let row: WeekStatsMenuBar.Row
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button { panel.click { panel.sources.openWeekStats() } } label: {
            PanelBlock(title: WeekStatsText.sidebarTitle(language: UIText.language), symbol: "chart.bar") {
                HStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: row.count).font(.system(size: 17, weight: .semibold).monospacedDigit())
                        Text(verbatim: row.unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.panelQuiet)
                    }
                    .fixedSize()
                    if let percent = row.percent { trend(percent) }
                    ViewThatFits(in: .horizontal) {
                        Sparkline(values: row.days.map(Double.init), color: Color(nsColor: NSColor(PanelLight.suggestion)))
                            .frame(minWidth: 30, idealWidth: 30, maxWidth: 72).frame(height: 20)
                        Color.clear.frame(width: 0, height: 20)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.panelQuiet)
                }
                .layoutPriority(1)
            } content: {
                EmptyView()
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
        .fixedSize()
        .foregroundStyle(Color(nsColor: NSColor(PanelBlockGround.heading(dark: scheme == .dark))))
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Capsule().fill(Color(nsColor: NSColor(PanelLight.suggestion)).opacity(0.14)))
    }
}

struct AutocompleteWidget: View {
    @ObservedObject var panel: FloatingPanel

    var body: some View {
        let title = tr("续写（Beta）", "Autocomplete (Beta)")
        PanelBlock(title: title, symbol: "text.append") {
            HStack(spacing: 7) {
                Text(panel.autocomplete ? tr("开", "On") : tr("关", "Off")).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    .accessibilityHidden(true)
                Toggle(title, isOn: Binding(get: { panel.autocomplete }, set: { on in panel.click { panel.setAutocomplete(on) } }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Color(nsColor: NSColor(PanelLight.suggestion)))
                    .disabled(!panel.autocompleteAvailable)
                    .overlay { if panel.autocomplete { LitSwitch().opacity(panel.autocompleteAvailable ? 1 : 0.5) } }
            }
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                if let reason = panel.autocompleteReason {
                    Text(AutocompleteSwitch.words.reason(reason)).font(.system(size: 11)).foregroundStyle(Color.panelWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if panel.autocompleteReason == .signIn {
                    Button(tr("登录…", "Sign In…")) { panel.click { panel.setAutocomplete(true) } }.controlSize(.small)
                }
                Text(panel.autocompleteDestination).font(.system(size: 11)).foregroundStyle(Color.panelQuiet)
                    .fixedSize(horizontal: false, vertical: true)
                if panel.autocompleteReason == nil, let summary = panel.autocompleteSummary {
                    Text(summary).font(.system(size: 11)).foregroundStyle(Color.panelQuiet).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .blockText()
        }
    }
}

private struct LitSwitch: View {
    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Color(nsColor: NSColor(PanelLight.suggestion)))
                .overlay(alignment: .trailing) { Capsule().fill(.white).frame(width: proxy.size.width * 0.56).padding(1.5) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
