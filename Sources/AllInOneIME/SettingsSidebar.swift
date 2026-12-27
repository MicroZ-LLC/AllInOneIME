import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
final class SettingsSidebarModel: ObservableObject {
    static let shared = SettingsSidebarModel(defaults: .standard)
    static let compactKey = "settingsSidebarCompact"
    static let compactWidth: CGFloat = 76
    static let fullWidths: ClosedRange<CGFloat> = 200...280

    private let defaults: UserDefaults?
    var fullWidth: CGFloat = 230

    @Published private(set) var compact: Bool {
        didSet { defaults?.set(compact, forKey: Self.compactKey) }
    }
    @Published private(set) var searching = false
    @Published var query = "" {
        didSet { if query.isEmpty, !oldValue.isEmpty { searching = false } }
    }

    init(defaults: UserDefaults?, compact: Bool = false) {
        self.defaults = defaults
        self.compact = defaults?.bool(forKey: Self.compactKey) ?? compact
    }

    var isFull: Bool { !compact || searching || !query.isEmpty }

    var toggleTitle: String { isFull ? tr("只显示图标", "Show icons only") : tr("显示名称", "Show names") }

    func toggle() {
        compact = isFull
        endSearch()
    }

    func openSearch() { searching = true }

    func searchLeft() { if query.isEmpty { searching = false } }

    func pagePicked() { if compact { endSearch() } }

    func endSearch() {
        if !query.isEmpty { query = "" }
        if searching { searching = false }
    }
}

struct SettingsSidebarColumn: ViewModifier {
    @ObservedObject var sidebar: SettingsSidebarModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .modifier(SettingsSidebarWidth(fullness: sidebar.isFull ? 1 : 0, full: sidebar.fullWidth) { sidebar.fullWidth = $0 })
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: sidebar.isFull)
    }
}

private struct SettingsSidebarWidth: ViewModifier, Animatable {
    var fullness: CGFloat
    let full: CGFloat
    let dragged: (CGFloat) -> Void

    nonisolated var animatableData: CGFloat {
        get { fullness }
        set { fullness = newValue }
    }

    func body(content: Content) -> some View {
        let compact = SettingsSidebarModel.compactWidth, range = SettingsSidebarModel.fullWidths
        let width = compact + (full - compact) * fullness
        let draggable = fullness == 1
        content
            .background(SettingsSidebarSplitItem(draggable: draggable, width: full))
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                if draggable, range.contains($0) { dragged($0) }
            }
            .navigationSplitViewColumnWidth(
                min: draggable ? range.lowerBound : width, ideal: width,
                max: draggable ? range.upperBound : width)
    }
}

private struct SettingsSidebarSplitItem: NSViewRepresentable {
    let draggable: Bool
    let width: CGFloat

    func makeNSView(context: Context) -> SplitItemView { SplitItemView(draggable: draggable) }

    func updateNSView(_ view: SplitItemView, context: Context) {
        let opened = draggable && !view.draggable
        view.draggable = draggable
        DispatchQueue.main.async { [weak view, width] in
            view?.keepOpen()
            if opened { view?.split?.view.setPosition(width, ofDividerAt: 0) }
        }
    }

    final class SplitItemView: NSView {
        var draggable: Bool

        init(draggable: Bool) {
            self.draggable = draggable
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        var split: (view: NSSplitView, sidebar: NSSplitViewItem)? {
            for view in sequence(first: self as NSView, next: \.superview) {
                guard let view = view as? NSSplitView, let controller = view.delegate as? NSSplitViewController,
                    let sidebar = controller.splitViewItems.first
                else { continue }
                return (view, sidebar)
            }
            return nil
        }

        private var collapsible: NSKeyValueObservation?

        func keepOpen() {
            guard collapsible == nil, let item = split?.sidebar else { return }
            item.canCollapse = false
            collapsible = item.observe(\.canCollapse) { item, _ in
                MainActor.assumeIsolated { if item.canCollapse { item.canCollapse = false } }
            }
        }

        override func layout() {
            super.layout()
            keepOpen()
        }
    }
}

struct SettingsSidebarSearch: View {
    @ObservedObject var sidebar: SettingsSidebarModel
    let submit: () -> Void
    let move: (Int) -> KeyPress.Result
    @FocusState private var focused: Bool
    @State private var composing = false

    var body: some View {
        if sidebar.isFull { field } else { button }
    }

    private var field: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("", text: $sidebar.query)
                .textFieldStyle(.plain)
                .accessibilityLabel(tr("搜索设置…", "Search settings…"))
                .overlay(alignment: .leading) {
                    if sidebar.query.isEmpty, !composing {
                        Text(tr("搜索设置…", "Search settings…")).foregroundStyle(Color.quietOnSidebarGlass).lineLimit(1)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .focused($focused)
                .onSubmit(submit)
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.escape) {
                    guard !sidebar.query.isEmpty || sidebar.searching else { return .ignored }
                    sidebar.endSearch()
                    return .handled
                }
            if !sidebar.query.isEmpty {
                Button {
                    sidebar.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel(tr("清除搜索", "Clear the search"))
            }
        }
        .modifier(SettingsSearchCapsule())
        .onReceive(NotificationCenter.default.publisher(for: NSControl.textDidChangeNotification).receive(on: RunLoop.main)) { change in
            composing = focused && Self.isComposing(change)
        }
        .onChange(of: focused) {
            guard !focused else { return }
            composing = false
            sidebar.searchLeft()
        }
    }

    private static func isComposing(_ change: Notification) -> Bool {
        guard let editor = change.userInfo?["NSFieldEditor"] as? NSTextView else { return false }
        return editor.hasMarkedText() && !editor.string.isEmpty
    }

    private var button: some View {
        Button {
            sidebar.openSearch()
            DispatchQueue.main.async { focused = true }
        } label: {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .modifier(SettingsSearchCapsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(tr("搜索设置…", "Search settings…"))
        .accessibilityLabel(tr("搜索设置…", "Search settings…"))
    }
}

struct SettingsSearchCapsule: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var fill: Color {
        guard SettingsSidebarLook(contrast: contrast, reduceTransparency: reduceTransparency) == .glass else {
            return Color(nsColor: .controlBackgroundColor)
        }
        return Color.white.opacity(scheme == .dark ? 0.14 : 0.5)
    }

    func body(content: Content) -> some View {
        content
            .frame(minHeight: 16)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            .padding(.horizontal, 12)
    }
}

struct SettingsSidebarRow: View {
    let page: SettingsPage
    let worst: Doctor.Status?
    let updates: Int
    let full: Bool
    var selected = false
    var language = UIText.language

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var ink: Color {
        guard selected else { return .primary }
        return Color(nsColor: SettingsSidebarLook(contrast: contrast, reduceTransparency: reduceTransparency).chosenInk)
    }

    var body: some View {
        HStack(spacing: 0) {
            if full { named } else { iconOnly }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .help(full ? "" : page.title)
    }

    private var named: some View {
        Label {
            HStack {
                Text(page.title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(ink).lineLimit(1).padding(.leading, 4)
                Spacer(minLength: 4)
                if let worst { dot(worst).padding(.trailing, 5) }
                if updates > 0 { count.padding(.trailing, 5) }
            }
        } icon: {
            icon
        }
        .accessibilityLabel(spokenLabel)
    }

    private var iconOnly: some View {
        icon
            .overlay(alignment: .topTrailing) {
                if let worst { dot(worst).offset(x: 4, y: -3) }
            }
            .overlay(alignment: worst == nil ? .topTrailing : .bottomTrailing) {
                if updates > 0 { count.offset(x: 8, y: worst == nil ? -5 : 4) }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
    }

    @ViewBuilder private var icon: some View {
        if page == .about {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
        } else {
            Image(systemName: page.outlineSymbol).font(.system(size: 15, weight: .medium)).foregroundStyle(ink)
                .frame(width: 26, height: 24).accessibilityHidden(true)
        }
    }

    private func dot(_ status: Doctor.Status) -> some View {
        Circle().fill(TroubleshootSheet.color(status)).frame(width: 8, height: 8)
            .background(Circle().fill(.white).padding(-1.5))
            .accessibilityHidden(true)
    }

    private var count: some View {
        Text("\(updates)").font(.system(size: 9, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
            .padding(.horizontal, 3.5).frame(minWidth: 13, minHeight: 13)
            .background(Capsule().fill(Color(white: 0.38)))
            .fixedSize()
            .accessibilityHidden(true)
    }

    private var spokenLabel: String {
        let label = Self.spoken(page, worst)
        return updates > 0 ? label + tr("：", ": ") + ExtensionSourceText.updates(updates) : label
    }

    static func spoken(_ page: SettingsPage, _ worst: Doctor.Status?) -> String {
        guard let worst else { return page.title }
        return page.title + tr("：", ": ") + (worst == .problem ? tr("有问题", "Has a problem") : tr("有提醒", "Has a warning"))
    }
}

struct SettingsSidebarToggle: View {
    @ObservedObject var settings: SettingsModel
    @ObservedObject var sidebar: SettingsSidebarModel

    var body: some View {
        Button {
            sidebar.toggle()
        } label: {
            Image(systemName: "sidebar.left").font(.system(size: 15)).frame(width: 24, height: 20)
        }
        .buttonStyle(.accessoryBar)
        .keyboardShortcut("s", modifiers: [.control, .command])
        .help(sidebar.toggleTitle)
        .accessibilityLabel(sidebar.toggleTitle)
        .padding(.leading, 6).padding(.top, 2)
        .frame(maxHeight: .infinity)
    }

    static func add(to window: NSWindow, settings: SettingsModel, sidebar: SettingsSidebarModel) {
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .leading
        let button = NSHostingView(rootView: SettingsSidebarToggle(settings: settings, sidebar: sidebar))
        button.frame.size = NSSize(width: button.fittingSize.width, height: 28)
        accessory.view = button
        window.addTitlebarAccessoryViewController(accessory)
    }
}
