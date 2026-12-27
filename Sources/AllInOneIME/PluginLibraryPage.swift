import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PluginLibraryPage<Extensions: View>: View {
    @ObservedObject var model: SettingsModel
    let actions: CommandActions
    let banners: AnyView?
    @ViewBuilder let extensions: (String) -> Extensions
    @StateObject private var stage: PluginStageModel
    @State private var query: String
    @State private var filter = PluginFilter.all
    @State private var removing: InstalledPlugin?
    @State private var removingAddon: Addon?
    @State private var columns = 6
    @State private var scrolled = false
    @State private var picked: CommandShelf.Tab
    @FocusState private var focus: CommandsFocus?

    init(model: SettingsModel, actions: CommandActions, banners: AnyView?, @ViewBuilder extensions: @escaping (String) -> Extensions) {
        (self.model, self.actions, self.banners, self.extensions) = (model, actions, banners, extensions)
        let shown = CommandsShown.forImage
        _query = State(initialValue: shown.query)
        _picked = State(initialValue: model.commandsPlace.tab)
        _stage = StateObject(wrappedValue: PluginStageModel(run: shown.run ?? PluginStageModel.runPlugin))
    }

    private struct Chosen: Equatable {
        var item: PluginShelf.Item?
        var plugin: InstalledPlugin?
    }

    private var tab: CommandShelf.Tab { model.commandsPlace.tab }
    private var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searching: Bool { !words.isEmpty }

    var body: some View {
        let contents = CommandsContents(model: model, query: words, filter: filter)
        let tile = model.commandsPlace.current(in: contents.shelf, searching: searching, preferring: searching ? nil : contents.demo)
        let item = tile.flatMap(contents.item), plugin = tile.flatMap(contents.plugin)
        GeometryReader { page in
            askingBeforeAddonGoes(column(contents, tile, compact: page.size.height < CommandsLayout.compactBelow))
                .frame(width: page.size.width, height: page.size.height, alignment: .top)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: Chosen(item: item, plugin: plugin), initial: true) { _, now in
            stage.config = model.config
            stage.show(now.item, plugin: now.plugin)
            if !CommandsShown.forImage.typed.isEmpty { stage.typed = CommandsShown.forImage.typed }
        }
        .onChange(of: model.config) { stage.config = model.config }
        .onChange(of: model.spot, initial: true) { if let tab = model.spot?.commandsTab { show(tab) } }
        .onChange(of: searching) { if !searching { model.commandsPlace.searchEnded() } }
        .onDisappear { stage.leave() }
        .onExitCommand { query = "" }
        .confirmationDialog(
            tr("移除这个插件？", "Remove this plugin?"),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
        ) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let removing { model.uninstall(removing) }
                removing = nil
            }
        } message: {
            if let removing {
                let (name, folder) = (model.config.commandPrefix + removing.name, ExtensionStore.abbreviated(removing.directory.path))
                Text(
                    tr(
                        "\(name)：它的文件夹（\(folder)）会移到废纸篓，还可以从那里放回来。",
                        "\(name): its folder (\(folder)) goes to the Trash, so you can still put it back."))
            }
        }
    }

    private func askingBeforeAddonGoes(_ content: some View) -> some View {
        content.confirmationDialog(
            tr("移除这个插件？", "Remove this plugin?"),
            isPresented: Binding(get: { removingAddon != nil }, set: { if !$0 { removingAddon = nil } })
        ) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let addon = removingAddon { model.setAddon(addon.id, installed: false) }
                removingAddon = nil
            }
        } message: {
            if let addon = removingAddon {
                let name = model.config.commandPrefix + addon.id
                Text(tr("\(name) 不再出现在命令列表里；随时可以在这里装回来。", "\(name) leaves the command list; you can install it here again at any time."))
            }
        }
    }

    private func show(_ tab: CommandShelf.Tab) {
        query = ""
        model.commandsPlace.open(tab)
    }

    private func column(_ contents: CommandsContents, _ tile: CommandShelf.Tile?, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            titleRow(contents)
            pickerRow
            banners
            CommandsProblems(model: model, library: tab == .plugins || searching)
            stageView(contents, tile, compact: compact).fixedSize(horizontal: false, vertical: true)
            tilesArea(contents, chosen: tile, compact: compact)
        }
        .padding(.horizontal, 20).padding(.top, compact ? 10 : 20)
    }

    @ViewBuilder private func stageView(_ contents: CommandsContents, _ tile: CommandShelf.Tile?, compact: Bool) -> some View {
        switch tile {
        case .plugin:
            if let tile, let item = contents.item(tile), let shown = stage.stage, shown.item.id == item.id {
                PluginStageView(
                    model: model, stage: stage, shown: shown, icon: contents.look(tile).icon, plugin: contents.plugin(tile),
                    everyItem: contents.everything.items, compact: compact, fieldFocused: $focus,
                    install: { install(item) }, remove: { removing = $0 })
            }
        case let .addon(name):
            if let addon = Addon.named(name) { AddonStage(model: model, addon: addon, compact: compact) { removingAddon = addon } }
        case let .unloaded(folder):
            ReasonStage(title: folder, name: "", reason: contents.reason(folder), compact: compact) { EmptyView() }
        case let .builtin(name):
            if let command = Command.builtins.first(where: { $0.name == name }) {
                BuiltinStage(model: model, command: command, compact: compact, actions: actions)
            }
        case let .own(name):
            if let command = contents.own(name) {
                OwnCommandStage(
                    model: model, command: command, compact: compact, edit: { actions.edit(command) }, remove: { actions.remove(command) })
            }
        case let .refused(index):
            if let refused = contents.refused(index) {
                ReasonStage(
                    title: refused.name ?? "?", name: model.config.commandPrefix + (refused.name ?? "?"), reason: UIText.describe(refused),
                    compact: compact
                ) { actions.removeRefused(refused) }
            }
        case .add: AddCommandStage(compact: compact, canSave: model.canSave, add: actions.add)
        case nil: EmptyView()
        }
    }

    private func install(_ item: PluginShelf.Item) {
        guard let entry = model.libraryEntries?.first(where: { $0.name == item.id }) else { return }
        choose(.plugin(item.id))
        model.install(entry)
    }

    private func choose(_ tile: CommandShelf.Tile) { model.commandsPlace.choose(tile, searching: searching) }

    private func titleRow(_ contents: CommandsContents) -> some View {
        HStack(spacing: 10) {
            Text(SettingsPage.commands.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if model.libraryBusy { ProgressView().controlSize(.small) }
            Spacer()
            if !searching, tab == .plugins, let fetch = model.libraryFetchTitle {
                Button(fetch) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
            if !searching, tab == .plugins {
                PluginFilterMenu(filter: $filter, count: contents.pluginCount, categories: contents.categories)
            }
        }
        .frame(height: 24)
    }

    private var pickerRow: some View {
        HStack(spacing: 10) {
            if !searching {
                Picker(SettingsPage.commands.title, selection: $picked) {
                    ForEach(CommandShelf.Tab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .onChange(of: picked) {
                    guard picked != tab else { return }
                    if model.spot != nil { model.spot = nil }
                    model.commandsPlace.open(picked)
                }
                .onChange(of: tab, initial: true) { picked = tab }
            }
            Spacer(minLength: 0)
            searchField
        }
    }

    private var searchField: some View {
        let label = tr("搜索命令", "Search commands")
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.quietText).accessibilityHidden(true)
            TextField("", text: $query)
                .textFieldStyle(.plain).labelsHidden().quietPrompt(label, shown: query.isEmpty)
                .accessibilityLabel(label).focused($focus, equals: .search)
                .onKeyPress(.downArrow) {
                    focus = .shelf
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard !query.isEmpty else { return .ignored }
                    query = ""
                    return .handled
                }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain).accessibilityLabel(tr("清除搜索", "Clear the search"))
            }
        }
        .padding(.horizontal, 8).frame(minWidth: 120, maxWidth: 190).frame(height: 28)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }

    private func tilesArea(_ contents: CommandsContents, chosen: CommandShelf.Tile?, compact: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CommandTiles(shelf: contents.shelf, chosen: chosen, look: contents.look, focused: focus == .shelf, compact: compact) {
                        tile in
                        choose(tile)
                        focus = .shelf
                        if tile == .add, model.canSave { actions.add() }
                    }
                    CommandsBelowTiles(model: model, contents: contents, tab: tab, query: words, add: actions.add, extensions: extensions)
                }
                .padding(.bottom, 20)
                .onGeometryChange(for: Int.self) {
                    PluginShelfGrid.columns(width: $0.size.width)
                } action: {
                    columns = $0
                }
                .onGeometryChange(for: Bool.self) {
                    $0.frame(in: .named(CommandsLayout.space)).minY < -0.5
                } action: {
                    scrolled = $0
                }
            }
            .coordinateSpace(.named(CommandsLayout.space))
            .overlay(alignment: .top) { if scrolled { Divider() } }
            .focusable().focusEffectDisabled().focused($focus, equals: .shelf)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                move(press.key, contents.shelf, from: chosen, proxy)
                return .handled
            }
            .onKeyPress(.return) {
                act(on: chosen, contents)
                return .handled
            }
            .onKeyPress(characters: .alphanumerics, phases: .down) { press in
                guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
                search(with: press.characters)
                return .handled
            }
            .onAppear { reveal(proxy) }
            .onChange(of: tab) { reveal(proxy) }
        }
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        if let spot = model.spot, spot == .scriptExtensions || spot == .extensionSources {
            DispatchQueue.main.async { proxy.scrollTo(spot, anchor: .top) }
        } else if let tile = model.commandsPlace.picked(searching: searching) {
            CommandTiles.reveal(tile, proxy)
        }
    }

    private func search(with typed: String) {
        query += typed
        focus = .search
        DispatchQueue.main.async { (NSApp.keyWindow?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil) }
    }

    private func move(_ key: KeyEquivalent, _ shelf: CommandShelf, from tile: CommandShelf.Tile?, _ proxy: ScrollViewProxy) {
        let moves: [KeyEquivalent: PluginShelfGrid.Move] = [.leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down]
        let grid = PluginShelfGrid(sections: shelf.sections.map { $0.tiles.map(\.id) }, columns: columns)
        guard let move = moves[key], let id = grid.moved(from: tile?.id, move), let next = shelf.tiles.first(where: { $0.id == id }) else {
            return
        }
        choose(next)
        CommandTiles.reveal(next, proxy)
    }

    private func act(on tile: CommandShelf.Tile?, _ contents: CommandsContents) {
        switch tile {
        case .plugin:
            guard let item = tile.flatMap(contents.item) else { return }
            if item.isInstalled { focus = .field } else if item.state == .available, model.canSave { install(item) }
        case let .addon(name): if model.canSave, !model.config.hasAddon(name) { model.setAddon(name, installed: true) }
        case let .builtin(name):
            guard let command = Command.builtins.first(where: { $0.name == name }),
                BuiltinText.preset(of: command, in: model)?.deleted != true
            else { return }
            actions.settings(command)?()
        case let .own(name): if model.canSave, let command = contents.own(name) { actions.edit(command) }
        case .add: if model.canSave { actions.add() }
        case .unloaded, .refused, nil: return
        }
    }
}
