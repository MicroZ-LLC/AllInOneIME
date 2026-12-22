import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PluginLibraryPage: View {
    enum Focus: Hashable { case search, field, shelf }
    enum Filter: Hashable { case all, installed, category(PluginCategory) }

    @ObservedObject var model: SettingsModel
    let back: () -> Void
    let showBuiltin: (String) -> Void
    let newCommand: () -> Void
    @StateObject private var stage: PluginStageModel
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var chosen: String?
    @State private var removing: InstalledPlugin?
    @State private var columns = 6
    @State private var scrolled = false
    @FocusState private var focus: Focus?

    static let filtersFrom = 12
    private static let compactBelow: CGFloat = 560

    struct Shown {
        var query = ""
        var typed = ""
        var settings = false
        var run: PluginStageModel.Run?
    }

    static var shownForImage = Shown()
    private static let shelfSpace = "pluginShelf"

    init(model: SettingsModel, back: @escaping () -> Void, showBuiltin: @escaping (String) -> Void,
         newCommand: @escaping () -> Void) {
        (self.model, self.back, self.showBuiltin, self.newCommand) = (model, back, showBuiltin, newCommand)
        let shown = Self.shownForImage
        _query = State(initialValue: shown.query)
        _stage = StateObject(wrappedValue: PluginStageModel(run: shown.run ?? PluginStageModel.runPlugin))
        _chosen = State(initialValue: model.route.plugin)
    }

    private struct Chosen: Equatable {
        var item: PluginShelf.Item?
        var plugin: InstalledPlugin?
    }

    var body: some View {
        let everything = shelf(query: "", filter: .all)
        let shelf = shelf(query: query, filter: filter)
        let item = current(in: shelf)
        let plugin = item.flatMap { item in model.plugins.first { $0.name == item.id } }
        GeometryReader { page in
            column(shelf, everything, item, plugin, compact: page.size.height < Self.compactBelow)
                .frame(width: page.size.width, height: page.size.height, alignment: .top)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: Chosen(item: item, plugin: plugin), initial: true) { _, now in
            stage.config = model.config
            stage.show(now.item, plugin: now.plugin)
            if !Self.shownForImage.typed.isEmpty { stage.typed = Self.shownForImage.typed }
        }
        .onChange(of: model.config) { stage.config = model.config }
        .onAppear { model.refreshLibrary() }
        .onDisappear { stage.leave() }
        .onExitCommand { escape() }
        .confirmationDialog(tr("移除这个插件？", "Remove this plugin?"),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let removing { model.uninstall(removing) }
                removing = nil
            }
        } message: {
            if let removing {
                let (name, folder) = (model.config.commandTrigger + removing.name, ExtensionStore.abbreviated(removing.directory.path))
                Text(tr("\(name)：它的文件夹（\(folder)）会移到废纸篓，还可以从那里放回来。",
                        "\(name): its folder (\(folder)) goes to the Trash, so you can still put it back."))
            }
        }
    }

    private func column(_ shelf: PluginShelf, _ everything: PluginShelf, _ item: PluginShelf.Item?, _ plugin: InstalledPlugin?,
                        compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            titleRow(everything)
            problems
            ForEach(shelf.builtins, id: \.self) { name in builtinNote(name) }
            if let item, let shown = stage.stage, shown.item.id == item.id {
                PluginStageView(model: model, stage: stage, shown: shown, icon: icon(item), plugin: plugin, everyItem: everything.items,
                                compact: compact, fieldFocused: $focus, install: { install(item) }, remove: { removing = $0 })
                    .fixedSize(horizontal: false, vertical: true)
            }
            shelfArea(shelf, chosen: item?.id, compact: compact)
        }
        .padding(.horizontal, 20).padding(.top, compact ? 10 : 20)
    }

    private func shelf(query: String, filter: Filter) -> PluginShelf {
        let category: PluginCategory? = if case let .category(category) = filter { category } else { nil }
        return PluginShelf.build(installed: model.plugins, entries: model.libraryEntries ?? [], status: model.libraryStatus,
                                 chinese: UIText.chinese, query: query, category: category, installedOnly: filter == .installed)
    }

    private func current(in shelf: PluginShelf) -> PluginShelf.Item? {
        shelf.items.first { $0.id == chosen }
            ?? shelf.available.first { item in item.samples.contains { $0.result != nil } }
            ?? shelf.available.first ?? shelf.installed.first
    }

    private func icon(_ item: PluginShelf.Item) -> IconToken {
        if let plugin = model.plugins.first(where: { $0.name == item.id }) { return IconToken.plugin(plugin) }
        return model.libraryEntries?.first { $0.name == item.id }?.iconToken ?? IconToken(.plugin, color: .pink)
    }

    private func install(_ item: PluginShelf.Item) {
        guard let entry = model.libraryEntries?.first(where: { $0.name == item.id }) else { return }
        chosen = item.id
        model.install(entry)
    }

    private func escape() {
        if query.isEmpty { back() } else { query = "" }
    }

    private func titleRow(_ everything: PluginShelf) -> some View {
        HStack(spacing: 10) {
            BackButton(page: .commands, label: BackButton.toCommands, action: back)
            Text(SettingsPage.plugins.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if model.libraryBusy { ProgressView().controlSize(.small) }
            Spacer()
            filters(everything)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.quietText).accessibilityHidden(true)
                TextField("", text: $query)
                    .textFieldStyle(.plain).labelsHidden().quietPrompt(tr("搜索插件", "Search plugins"), shown: query.isEmpty)
                    .accessibilityLabel(tr("搜索插件", "Search plugins")).focused($focus, equals: .search)
                    .onKeyPress(.downArrow) {
                        focus = .shelf
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        escape()
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel(tr("清除搜索", "Clear the search"))
                }
            }
            .padding(.horizontal, 8).frame(minWidth: 120, maxWidth: 190).frame(height: 28)
            .background(.quaternary.opacity(0.6), in: Capsule())
        }
    }

    @ViewBuilder private var problems: some View {
        if let error = model.libraryError {
            HStack(alignment: .firstTextBaseline) {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer()
                Button(tr("重试", "Retry")) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
        }
        if let error = model.pluginError { Text(error).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true) }
    }

    @ViewBuilder private func builtinNote(_ name: String) -> some View {
        if let command = Command.builtins.first(where: { $0.name == name }) {
            let shown = model.config.commandTrigger + BuiltinRow.name(of: command, in: model)
            let plain = UIText.verbatim(BuiltinRow.name(of: command, in: model))
            HStack(spacing: 10) {
                LightTile(IconToken.command(command), size: 26)
                Text(model.triggered(tr("@\(plain) 是自带的命令", "@\(plain) is built in")))
                Spacer()
                Button(tr("去看看", "Go to Commands", key: "pluginLibrary.goToCommands")) { showBuiltin(name) }
                    .accessibilityLabel(tr("去看看", "Go to Commands", key: "pluginLibrary.goToCommands") + " " + shown)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    @ViewBuilder private func filters(_ everything: PluginShelf) -> some View {
        let items = everything.items
        if items.count >= Self.filtersFrom, query.isEmpty || !shelf(query: query, filter: .all).items.isEmpty {
            Picker(tr("显示", "Show", key: "pluginLibrary.filter"), selection: $filter) {
                Text(tr("全部", "All")).tag(Filter.all)
                Text(tr("已安装", "Installed")).tag(Filter.installed)
                Divider()
                ForEach(PluginCategory.allCases.filter { category in items.contains { $0.category == category } }, id: \.self) { category in
                    Text(category.title).tag(Filter.category(category))
                }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize()
        }
    }

    private func shelfArea(_ shelf: PluginShelf, chosen shown: String?, compact: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PluginShelfView(shelf: shelf, chosen: shown, trigger: model.config.commandTrigger, icon: icon,
                                    focused: focus == .shelf, compact: compact) { id in
                        chosen = id
                        focus = .shelf
                    }
                    if shelf.installed.isEmpty, shelf.available.isEmpty { empty(shelf) }
                    Text(tr("插件库里的插件都经过审核和签名；打开时才会联网（\(model.libraryHost)）。",
                            "Library plugins are reviewed and signed; the library is fetched only when you open it (\(model.libraryHost))."))
                        .font(.caption).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 20)
                .onGeometryChange(for: Int.self) { PluginShelfGrid.columns(width: $0.size.width) } action: { columns = $0 }
                .onGeometryChange(for: Bool.self) { $0.frame(in: .named(Self.shelfSpace)).minY < -0.5 } action: { scrolled = $0 }
            }
            .coordinateSpace(.named(Self.shelfSpace))
            .overlay(alignment: .top) { if scrolled { Divider() } }
            .focusable().focusEffectDisabled().focused($focus, equals: .shelf)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                move(press.key, in: shelf, from: shown, proxy)
                return .handled
            }
            .onKeyPress(.return) {
                act(on: current(in: shelf))
                return .handled
            }
            .onAppear { if let id = model.route.plugin { PluginShelfView.reveal(id, proxy) } }
        }
    }

    private func move(_ key: KeyEquivalent, in shelf: PluginShelf, from shown: String?, _ proxy: ScrollViewProxy) {
        let moves: [KeyEquivalent: PluginShelfGrid.Move] = [.leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down]
        let grid = PluginShelfGrid(sections: [shelf.installed.map(\.id), shelf.available.map(\.id)], columns: columns)
        guard let move = moves[key], let id = grid.moved(from: shown, move) else { return }
        chosen = id
        PluginShelfView.reveal(id, proxy)
    }

    private func act(on item: PluginShelf.Item?) {
        guard let item else { return }
        if item.isInstalled { focus = .field } else if item.state == .available, model.canSave { install(item) }
    }

    @ViewBuilder private func empty(_ shelf: PluginShelf) -> some View {
        if !query.isEmpty {
            if shelf.builtins.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("没有找到「\(query)」", "Nothing found for “\(query)”")).font(.headline)
                    Text(tr("也可以自己写一个命令。", "You can also make your own command.")).foregroundStyle(Color.quietText)
                    Button(tr("添加命令…", "Add Command…"), action: newCommand)
                }
            }
        } else if model.libraryEntries != nil {
            Text(tr("插件库里暂时没有这个版本能用的插件。", "The library has no plugins for this version yet.")).foregroundStyle(Color.quietText)
        }
    }
}

extension PluginShelf {
    var items: [Item] { installed + available }
}

extension PluginCategory {
    var title: String {
        switch self {
        case .calculate: return tr("计算", "Calculate")
        case .lookup: return tr("查询", "Look up")
        case .text: return tr("文字", "Text")
        case .developer: return tr("开发", "Developer")
        case .post: return tr("发布", "Post")
        }
    }
}
