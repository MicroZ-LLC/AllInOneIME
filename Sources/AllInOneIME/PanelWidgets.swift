import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

private struct WidgetsHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

private extension View {
    func measured() -> some View {
        background(GeometryReader { proxy in Color.clear.preference(key: WidgetsHeightKey.self, value: proxy.size.height) })
    }
}

struct FloatingPanelView: View {
    static func openHint(_ id: String) -> String {
        if SavedNotes.isInNotes(id) { return tr("在备忘录里打开", "Opens it in Notes") }
        if id.lowercased().hasPrefix("file:") { return tr("打开这个 Markdown 文件", "Opens the Markdown file") }
        return tr("在 Notion 里打开", "Opens it in Notion")
    }

    @ObservedObject var panel: FloatingPanel
    @ObservedObject var updates: UpdateController = .shared
    @ObservedObject var extensionSources: ExtensionSourceController = .shared
    @Environment(\.colorScheme) private var scheme

    static var glass = true
    static var behind: (image: NSImage, origin: CGPoint)?

    static let cornerRadius: CGFloat = 26
    static let gap: CGFloat = 10
    static let padding: CGFloat = 12
    static let wideColumn: CGFloat = 236
    static let narrowColumn: CGFloat = 170
    static let gridWidth = wideColumn + 2 * narrowColumn + 2 * gap
    static let width = gridWidth + 2 * padding

    private static let shadowRoom: CGFloat = 6

    var body: some View {
        let _ = panel.language
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        VStack(spacing: 0) {
            top
                .padding([.horizontal, .top], Self.padding).padding(.bottom, Self.gap - Self.shadowRoom)
                .fixedSize(horizontal: false, vertical: true)
                .measured()
            ScrollView(.vertical) {
                cards
                    .padding([.horizontal, .bottom], Self.padding).padding(.top, Self.shadowRoom)
                    .measured()
            }
            .scrollIndicators(.automatic)
        }
        .frame(width: Self.width, height: max(0, panel.height), alignment: .top)
        .background { glass }
        .clipShape(shape)
        .overlay { edge(shape) }
        .onPreferenceChange(WidgetsHeightKey.self) { height in
            MainActor.assumeIsolated { panel.measured(height: height) }
        }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            header
            notices
        }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            row {
                RemindersWidget(panel: panel).frame(width: Self.wideColumn)
                NotesWidget(panel: panel)
                if let week = panel.weekStats { WeekWidget(panel: panel, row: week).frame(width: Self.narrowColumn) }
            }
            row {
                TasksWidget(panel: panel)
                AutocompleteWidget(panel: panel).frame(width: Self.narrowColumn)
            }
            if !panel.scriptRuns.isEmpty { ScriptRunsWidget(panel: panel).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(width: Self.gridWidth)
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: Self.gap) { content() }.fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor.gradient))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("AllInOneIME").font(.system(size: 15, weight: .bold))
                let counts = panel.counts
                if !counts.isEmpty {
                    Text(counts).font(.system(size: 11.5)).foregroundStyle(Color.panelQuiet).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button {
                panel.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.panelQuiet)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(WidgetCardStyle.fill(scheme)))
                    .overlay(Circle().strokeBorder(WidgetCardStyle.stroke(scheme), lineWidth: 0.5))
                    .contentShape(Circle())
                    .hoverHighlight(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("刷新", "Refresh"))
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private var notices: some View {
        if let message = panel.message {
            Text(message).font(.system(size: 12)).foregroundStyle(Color.panelError).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetCard(scheme, radius: 14)
        }
        if let update = updates.available {
            PanelUpdateNotice(update: update, panel: panel)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .widgetCard(scheme, radius: 14)
        }
        ExtensionSourceNotice(sources: extensionSources) {
            panel.click { SettingsWindow.shared.show(page: .commands, spot: .extensionSources, activating: true) }
        }
    }

    @ViewBuilder
    private var glass: some View {
        let dark = scheme == .dark
        ZStack {
            if let behind = Self.behind {
                Color.clear.overlay(alignment: .topLeading) {
                    Image(nsImage: behind.image).offset(x: -behind.origin.x, y: -behind.origin.y)
                }
                (dark ? Color(white: 0.1).opacity(0.6) : Color.white.opacity(0.55))
            } else if Self.glass {
                GlassView(cornerRadius: Self.cornerRadius)
                if let ground = CandidateView.glassGround(dark: dark) { Color(nsColor: ground) }
            } else {
                Color(nsColor: CandidateView.background)
            }
            if !GlassView.isLiquid || Self.behind != nil {
                LinearGradient(colors: [.white.opacity(dark ? 0.07 : 0.28), .white.opacity(0)], startPoint: .top, endPoint: .center)
            }
        }
    }

    @ViewBuilder
    private func edge(_ shape: RoundedRectangle) -> some View {
        if !GlassView.isLiquid || !Self.glass || Self.behind != nil {
            let dark = scheme == .dark
            ZStack {
                shape.strokeBorder(Color.black.opacity(dark ? 0.5 : 0.1), lineWidth: 0.5)
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(dark ? 0.28 : 0.75), .white.opacity(dark ? 0.04 : 0.2)],
                        startPoint: .top, endPoint: .bottom), lineWidth: 1
                )
                .padding(0.5)
            }
        }
    }
}

enum WidgetCardStyle {
    static func fill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.16).opacity(0.55) : Color.white.opacity(0.6)
    }

    static func stroke(_ scheme: ColorScheme) -> Color {
        Color.white.opacity(scheme == .dark ? 0.1 : 0.7)
    }
}

extension View {
    func widgetCard(_ scheme: ColorScheme, radius: CGFloat = 18) -> some View {
        let card = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(card.fill(WidgetCardStyle.fill(scheme)))
            .overlay(card.strokeBorder(WidgetCardStyle.stroke(scheme), lineWidth: 0.5))
            .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.08), radius: 8, y: 3)
    }
}

struct WidgetCard<Accessory: View, Content: View>: View {
    let title: String
    let icon: CandidateView.Icon
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                HStack(spacing: 6) {
                    IconView(icon: icon, size: 18)
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.panelQuiet)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                accessory
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard(scheme)
    }
}

extension WidgetCard where Accessory == EmptyView {
    init(title: String, icon: CandidateView.Icon, @ViewBuilder content: () -> Content) {
        self.init(title: title, icon: icon, accessory: { EmptyView() }, content: content)
    }
}
