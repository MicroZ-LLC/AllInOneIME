import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

/// The menu bar panel drawn as widgets on one wide pane of glass: a design for the owner to choose from, not a look
/// anyone can turn on. Only `--showcase OUT-DIR style=A|B` sets it (`PanelWidgetsShowcase`); no setting, command or key
/// does, so the panel people use stays the list (`FloatingPanelView`). Both run the same panel (`FloatingPanel`): the same
/// rows, clicks, swipes, states and header; only how they're drawn differs.
@MainActor
enum PanelWidgets {
    enum Style: String, CaseIterable {
        /// Today's content as widgets: the reminders as a to-do card, the notes on a sticky note, the Claude tasks and the
        /// background commands with their status, this week's stats with a big number and a sparkline.
        case a = "A"
        /// A, and widgets that need no permission: the date and a big clock; CPU, memory and battery rings; CPU and
        /// memory sparklines (`PanelSystemSample`: sample values, nothing of the Mac is read).
        case b = "B"

        nonisolated var width: CGFloat { self == .a ? PanelWidgetsView.gridWidth + 2 * PanelWidgetsView.padding
            : PanelWidgetsView.gridWidth + PanelWidgetsView.gap + SystemColumn.width + 2 * PanelWidgetsView.padding }
        /// Taller than the list's (`FloatingPanel.maxHeight`): the cards sit side by side, so more shows at once.
        nonisolated var maxHeight: CGFloat { 600 }
    }

    /// Nil: the list. Set only by `--showcase … style=`.
    static var style: Style?

    /// What's behind the panel, blurred, for an offscreen render (nothing is behind its window there): drawn as its
    /// glass, `origin` being where the panel's top left corner is on the image.
    static var behind: (image: NSImage, origin: CGPoint)?
}

private struct WidgetsHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The widgets (`PanelWidgets`): the header, any notice, then the cards in rows on the glass; B adds a column of the
/// Mac's own (`SystemColumn`). Follows light and dark mode and the interface language (`tr`), as the list does.
struct PanelWidgetsView: View {
    @ObservedObject var panel: FloatingPanel
    let style: PanelWidgets.Style
    @ObservedObject var updates: UpdateController = .shared
    @ObservedObject var extensionSources: ExtensionSourceController = .shared
    @Environment(\.colorScheme) private var scheme

    static let cornerRadius: CGFloat = 26
    static let gap: CGFloat = 10
    static let padding: CGFloat = 12
    /// The to-do card's width, and the narrow cards' (notes, this week, autocomplete): three columns.
    static let wideColumn: CGFloat = 236
    static let narrowColumn: CGFloat = 170
    static let gridWidth = wideColumn + 2 * narrowColumn + 2 * gap

    var body: some View {
        let _ = panel.language  // drawn again in the other language
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        ScrollView(.vertical) {
            content.background(GeometryReader { proxy in
                Color.clear.preference(key: WidgetsHeightKey.self, value: proxy.size.height)
            })
        }
        .scrollIndicators(.automatic)
        .frame(width: style.width, height: max(0, min(panel.listHeight, style.maxHeight)))
        .background { glass }
        .clipShape(shape)
        .overlay { edge(shape) }
        .onPreferenceChange(WidgetsHeightKey.self) { height in
            MainActor.assumeIsolated { panel.listHeight = height }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            header
            notices
            if style == .b {
                HStack(alignment: .top, spacing: Self.gap) {
                    grid
                    SystemColumn(now: panel.now).frame(width: SystemColumn.width).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                grid
            }
        }
        .padding(Self.padding)
    }

    /// Three columns: the to-do card, the sticky note, this week; the tasks under the first two, autocomplete under
    /// this week; the background commands, while there are any, across.
    private var grid: some View {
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
            if !panel.scriptRuns.isEmpty { ScriptRunsWidget(panel: panel) }
        }
        .frame(width: Self.gridWidth)
    }

    /// Cards side by side, as tall as the tallest.
    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: Self.gap) { content() }.fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Header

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
                    Text(counts).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button { panel.refresh() } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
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

    /// What went wrong with a click, a new version, an extension source's trouble: each a strip across, as in the list.
    @ViewBuilder
    private var notices: some View {
        if let message = panel.message {
            Text(message).font(.system(size: 12)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetCard(scheme, radius: 14)
        }
        if let update = updates.available {
            PanelUpdateNotice(update: update, panel: panel)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .widgetCard(scheme, radius: 14)
        }
        ExtensionSourceNotice(sources: extensionSources) { panel.click { SettingsWindow.shared.show(page: .commands) } }
    }

    // MARK: Glass

    /// The system's glass on screen; in an offscreen render, the backdrop blurred (`PanelWidgets.behind`) and tinted
    /// as the system's would be.
    @ViewBuilder
    private var glass: some View {
        let dark = scheme == .dark
        ZStack {
            if let behind = PanelWidgets.behind {
                Color.clear.overlay(alignment: .topLeading) {
                    Image(nsImage: behind.image).offset(x: -behind.origin.x, y: -behind.origin.y)
                }
                (dark ? Color(white: 0.1).opacity(0.6) : Color.white.opacity(0.55))
            } else if FloatingPanelView.glass {
                GlassView(cornerRadius: Self.cornerRadius)
            } else {
                Color(nsColor: CandidateView.background)
            }
            // Light falling on the glass from above (Liquid Glass lights itself).
            if !GlassView.isLiquid || PanelWidgets.behind != nil {
                LinearGradient(colors: [.white.opacity(dark ? 0.07 : 0.28), .white.opacity(0)], startPoint: .top, endPoint: .center)
            }
        }
    }

    /// A bright upper edge fading downwards over a hairline, as the list's (Liquid Glass draws its own on screen).
    @ViewBuilder
    private func edge(_ shape: RoundedRectangle) -> some View {
        if !GlassView.isLiquid || !FloatingPanelView.glass || PanelWidgets.behind != nil {
            let dark = scheme == .dark
            ZStack {
                shape.strokeBorder(Color.black.opacity(dark ? 0.5 : 0.1), lineWidth: 0.5)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.28 : 0.75), .white.opacity(dark ? 0.04 : 0.2)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .padding(0.5)
            }
        }
    }
}

/// The cards' look: frosted, a shade lighter than the glass, a big rounded corner and a soft shadow.
enum WidgetCardStyle {
    static func fill(_ scheme: ColorScheme) -> Color {
        // Dark enough in dark mode, light enough in light mode, for the gray text on them over any wallpaper.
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

/// A widget: a card with its icon and title at the top (and at the right what it counts, or its switch), then what it
/// shows, filling the card.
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
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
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
