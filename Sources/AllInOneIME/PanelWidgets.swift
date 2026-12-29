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
    static let gap: CGFloat = 6
    static let padding: CGFloat = 12
    static let bottomPadding: CGFloat = 16
    static let gridWidth: CGFloat = 364
    static let narrowColumn = gridWidth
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
                    .padding(.horizontal, Self.padding).padding(.top, Self.shadowRoom).padding(.bottom, Self.bottomPadding)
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
            TasksWidget(panel: panel).fixedSize(horizontal: false, vertical: true)
            row {
                RemindersWidget(panel: panel)
                if !panel.notes.isEmpty { NotesWidget(panel: panel) }
            }
            AutocompleteWidget(panel: panel).fixedSize(horizontal: false, vertical: true)
            if !panel.scriptRuns.isEmpty { ScriptRunsWidget(panel: panel).fixedSize(horizontal: false, vertical: true) }
            WeekAndSettings(panel: panel, gap: Self.gap).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: Self.gridWidth)
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: Self.gap) { content() }.fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        let headline = panel.headline
        return HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(headline.first).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text(headline.then).font(.system(size: 12)).foregroundStyle(Color.panelQuiet).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(panel.reminderCount)
            HStack(spacing: 2) {
                headerButton("keyboard", KeyboardLockText.menuItem) { panel.click { KeyboardLockScreen.shared.lockKeyboard() } }
                headerButton("arrow.clockwise", tr("刷新", "Refresh")) { panel.refresh() }
            }
        }
        .padding(.leading, 8)
    }

    private func headerButton(_ symbol: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.panelQuiet)
                .frame(width: 22, height: 22)
                .contentShape(Circle())
                .hoverHighlight(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    @ViewBuilder
    private var notices: some View {
        if let message = panel.message {
            Text(message).font(.system(size: 12)).foregroundStyle(Color.panelError).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelBlock(.plain, scheme, radius: 14)
        }
        if let update = updates.available {
            PanelUpdateNotice(update: update, panel: panel)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .panelBlock(.plain, scheme, radius: 14)
        }
        ExtensionSourceNotice(sources: extensionSources) { panel.click { SettingsWindow.shared.show(page: .commands, spot: .extensionSources, activating: true) } }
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
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.28 : 0.75), .white.opacity(dark ? 0.04 : 0.2)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .padding(0.5)
            }
        }
    }
}
