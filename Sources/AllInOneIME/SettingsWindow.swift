import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import AuthenticationServices
import Carbon
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @StateObject var personalDictionaries = OffMainPublishLog.watched(PersonalDictionariesModel())
    @State var customModel = false
    @State var customProviderModel = false
    @State var commandEdit: CommandEdit?
    @State var commandToDelete: CustomCommand?
    @State var refusedToDelete: CustomCommand.Refused?
    @State var editingKey: Provider?
    @State private var keySheet: KeySheetRequest?
    @State private var editingNotionToken = false
    @State var page: SettingsPage
    @ObservedObject var sidebar: SettingsSidebarModel
    @State var chosen = 0
    @State var openChip: Input?
    let chipShown: Input?
    @State var aiMore = SettingsDisclosure()
    @State var troubleshooting = false
    @State var foldersAndSources = SettingsDisclosure()
    @State var showsOtherFolders = false
    @ObservedObject var packs = LanguagePackManager.shared
    @ObservedObject var codingPacks = CodingPackManager.shared
    @ObservedObject var extensionSources = ExtensionSourceController.shared
    @State var packToRemove: LanguagePack?
    @State var packToDelete: LanguagePack?
    @ObservedObject var assistant: AssistantModel

    private let keySheetShown: Provider?
    private let troubleshootShown: Bool
    private let learnedShown: Bool

    @MainActor
    init(model: SettingsModel, page: SettingsPage? = nil, inputTab: Input? = nil, keySheetShown: Provider? = nil,
         assistant: AssistantModel? = nil, query: String = "", troubleshootShown: Bool = false, learnedShown: Bool = false,
         sidebar: SettingsSidebarModel? = nil) {
        self.model = model
        self.keySheetShown = keySheetShown
        self.troubleshootShown = troubleshootShown
        self.learnedShown = learnedShown
        _assistant = ObservedObject(wrappedValue: assistant ?? .shared)
        chipShown = inputTab
        _page = State(initialValue: page ?? Self.firstPage)
        self.sidebar = sidebar ?? SettingsSidebarModel(defaults: nil)
        self.sidebar.query = query
    }

    static let firstPage = SettingsPage.common

    static let addOutputLanguageID = "outputLanguages.add"

    private func shown() {
        (UIText.commandTrigger, UIText.magicChord) = (model.config.commandTrigger, model.config.magicChord)
        model.tuckAgain()
        assistant.expireUndo()
        assistant.dropStalePreview()
        assistant.probe()
        model.windowShown(discoverExtensions: page.listsScripts)
    }

    @ViewBuilder var loadErrorSection: some View {
        if let loadError = model.loadError {
            BlockSection {
                Label(tr("配置文件有误，未做修改：", "The config file has an error and was left as is: ") + loadError,
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Color.errorText)
                Button(tr("打开配置文件", "Open Config File")) { NSWorkspace.shared.openWithoutWaiting(model.configURL) }
            }
        }
    }

    var actionKeyRow: some View {
        LabeledContent {
            KeyRecorder(key: $model.config.actionKey)
        } label: {
            explained(SettingsSpot.actionKey.title, Self.actionKeyNote(model.config.actionKey, trigger: model.config.commandTrigger))
        }
        .settingsRow(.actionKey, shown: model.spot)
    }

    @ViewBuilder var inputSection: some View {
        BlockSection {
            VStack(alignment: .leading, spacing: 8) {
                explained(SettingsSpot.inputLanguages.title,
                          UIText.inputLanguagesHelp(model.config))
                HStack(spacing: 6) {
                    SettingsChips(items: model.config.inputLanguages,
                                  name: { SessionText.inputName($0, language: UIText.language, chinese: model.config.typedChinese) },
                                  firstNote: tr("默认", "default"),
                                  keepsOne: !(model.config.inputLanguages.count == 1 && model.config.inputLanguages.first != .english),
                                  reorder: { model.config.setOrder($0) }, remove: removeInputLanguage,
                                  move: { language, step in model.store.moveInputLanguage(language, by: step) })
                    if let coding = model.config.codingLanguage { codeChip(coding) }
                    addInputMenu
                }
            }
            .settingsRow(.inputLanguages, shown: model.spot)
            .disabled(!model.canSave)
            ForEach(model.config.inputs.filter { Self.hasOptions($0, model.config) }, id: \.self) { input in
                InputLinkRow(input: input, config: model.config) { openLanguage(input) }
            }
            Group {
                packRows
                CodeInputRow(model: model)
                switchKeyRow
                TranslateAsYouTypeRow(model: model)
            }
            .disabled(!model.canSave)
        }
    }

    @ViewBuilder var aiCommandsSection: some View {
        BlockSection {
            Text(model.triggered(tr("打 @ 加名字使用。预设的也可以改名字和提示词，移除后还能加回来。",
                                    "Type @ and the name. The presets can be renamed and edited too, and added back once removed.")))
                .font(.callout).foregroundStyle(.secondary)
                .settingsRow(.aiCommands, shown: model.spot)
            outputLanguagesRow
            AICommandsList(model: model)
            if model.config.improveTranslates {
                RestoreDefaultRow(title: SettingsSpot.improveTranslates.title + tr("：", ": ") + tr("开", "On"),
                                  note: RestoreDefaultRow.defaultIs(tr("关", "Off"))) {
                    model.config.improveTranslates = false
                }
                .settingsRow(.improveTranslates, shown: model.spot)
            }
            if Self.showsJargon(model.config) || model.jargonExists {
                LabeledContent {
                    HStack(spacing: 8) {
                        Text(model.jargonExists ? tr("\(model.jargonCount) 个词", "\(model.jargonCount) terms") : tr("未设置", "Not set"))
                            .foregroundStyle(.secondary)
                        Button(tr("选择文件…", "Choose File…")) { model.chooseJargonFile() }
                        Button(model.jargonExists ? tr("打开", "Open") : tr("新建", "New")) { model.openJargonFile() }
                    }
                } label: {
                    titled(SettingsSpot.jargonList.title, model.jargonExists ? model.jargonPath
                           : model.triggered(tr("@improve 用的词表，用默认提示词或提示词要黑话时会发给 AI：文本文件，每行一个词，可以加解释。",
                                                "Your terms for @improve, sent to the AI with its default prompt or one that asks for jargon: a text file, one term per line, optionally with its meaning.")))
                }
                .settingsRow(.jargonList, shown: model.spot)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    explained(SettingsSpot.questionContinueIn.title,
                              model.triggered(tr("@question 或 AI 命令的对话里按 ⌘⏎，到这些地方接着聊；第一个是默认。",
                                                 "⌘⏎ in a conversation of @question or an AI command continues it in one of these; the first is the default.")))
                    Spacer()
                    let missing = model.missingContinueChoices
                    if !missing.isEmpty {
                        Menu(tr("添加…", "Add…")) {
                            ForEach(missing, id: \.self) { destination in
                                Button(SessionText.name(destination, picked: model.config.agent,
                                                        custom: model.config.agentCommand, language: UIText.language)) {
                                    model.addContinueIn(destination)
                                }
                            }
                        }
                        .addMenu(tr("添加接着聊的地方", "Add a place to continue"))
                    }
                }
                SettingsChips(items: model.continueChoices,
                              name: {
                                  SessionText.shortName($0, picked: model.config.agent, custom: model.config.agentCommand, language: UIText.language)
                              },
                              firstNote: tr("默认", "default"),
                              reorder: { model.setContinueIn($0) }, remove: { model.removeContinueIn($0) })
            }
            .settingsRow(.questionContinueIn, shown: model.spot)
            BlockToggle(isOn: Binding(get: { model.config.rememberQuestions }, set: { model.setRememberQuestions($0) })) {
                explained(SettingsSpot.rememberQuestions.title,
                          model.triggered(tr("@question 后面不打字就列出最近 \(QuestionHistory.limit) 个问题和答案；关掉会忘掉它们。",
                                             "@question with nothing after it lists your last \(QuestionHistory.limit) questions and their answers; turning it off forgets them.")))
            }
            .settingsRow(.rememberQuestions, shown: model.spot)
            RecentQuestionsRow(model: model)
        }
        .disabled(!model.canSave)
    }

    var outputLanguagesRow: some View {
        LabeledContent {
            HStack(spacing: 6) {
                let chinese = model.config.typedChinese
                SettingsChips(items: model.config.outputLanguages, name: { UIText.name($0, typing: chinese) },
                              firstNote: nil,
                              reorder: { model.config.setOrder($0) }, remove: removeOutputLanguage)
                Menu(tr("添加…", "Add…")) {
                    ForEach(OutputLanguage.catalog.filter { !model.config.outputLanguages.contains($0) }) { language in
                        Button(UIText.name(language, typing: chinese)) { addOutputLanguage(language) }
                    }
                }
                .addMenu(tr("添加翻译语言", "Add a translation language"), full: model.config.outputLanguages.count < AIConfig.maxOutputLanguages
                    ? nil : tr("最多 \(AIConfig.maxOutputLanguages) 种翻译语言", "Up to \(AIConfig.maxOutputLanguages) translation languages"))
                .accessibilityIdentifier(Self.addOutputLanguageID)
            }
        } label: {
            if model.config.hasLanguageToTranslateInto {
                explained(SettingsSpot.outputLanguages.title, tr("每种一行，拖动排序", "A line in each; drag to reorder"))
            } else {
                let typed = model.config.inputLanguages.map { UIText.name(model.config.typedLanguage($0)) }.joined(separator: tr("、", ", "))
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsSpot.outputLanguages.title)
                    Text(tr("再加一种\(typed)以外的语言：句子不会翻译成它本来的语言",
                            "Add one besides \(typed): a sentence isn't translated into its own language"))
                        .font(.callout).foregroundStyle(Color.warningText).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .settingsRow(.outputLanguages, shown: model.spot)
    }

    static func showsJargon(_ config: Config) -> Bool {
        config.jargonFile != nil || config.improveAsksForJargon
    }

    @ViewBuilder var providerSection: some View {
        let facts = model.aiFacts
        let chosen = model.config.ai
        Group {
            if model.aiCards.choosing {
                BlockSection { AIChoiceSettings(model: model) }
            } else {
                AIChosenRow(choice: chosen, status: facts.status(chosen, config: model.config)) {
                    withAnimation(.easeOut(duration: 0.15)) { model.changeAICards { $0.change() } }
                }
                .settingsRow(.provider, shown: model.spot)
                .onAppear { model.aiPageShown() }
                if showsConnectionInline { BlockSection { connectionRows } }
            }
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var notesSection: some View {
        BlockSection {
            BlockPicker(tr("存到", "Save to"), selection: Binding(get: { model.config.notes.destination }, set: { destination in
                DispatchQueue.main.async { model.setNotesDestination(destination) }
            })) {
                Text(tr("备忘录", "Notes")).tag(NoteSettings.Destination.notes)
                Text("Notion").tag(NoteSettings.Destination.notion)
                Text(tr("文件夹（Obsidian 等）", "Folder (Obsidian or any)")).tag(NoteSettings.Destination.folder)
            }
            switch model.config.notes.destination {
            case .notes:
                EmptyView()
            case .folder:
                HStack {
                    Text(model.config.notes.folder ?? "").font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer()
                    Button(tr("选择文件夹…", "Choose Folder…")) { model.chooseNotesFolder() }
                }
                if model.config.notes.folderURL == nil {
                    Text(tr("还没选文件夹：笔记先存到备忘录", "No folder chosen: notes go to Notes until you choose one"))
                        .foregroundStyle(Color.warningText)
                } else if model.notesFolderMissing {
                    Text(NoteError.folderMissing(path: "").message(language: UIText.language)).foregroundStyle(Color.errorText)
                }
            case .notion:
                HStack {
                    Button(tr("创建集成…", "Create Integration…")) { NSWorkspace.shared.openWithoutWaiting(NotionAPI.integrationsPage) }
                    Text(tr("新建集成 → 内部 → 复制令牌", "New integration → Internal → copy the token"))
                        .font(BlockLayout.note).foregroundStyle(.secondary)
                }
                LabeledContent(tr("令牌", "Token")) {
                    KeyRowContent(state: model.notionTokenState, missing: tr("还没有设置", "Not set yet"),
                                  prompt: tr("粘贴 Notion 集成的令牌", "Paste a Notion integration token"),
                                  removeTitle: { everywhere in
                                      everywhere ? tr("从你所有的 Mac 上移除 Notion 令牌？", "Remove the Notion token from all your Macs?")
                                          : tr("从这台 Mac 上移除 Notion 令牌？", "Remove the Notion token from this Mac?")
                                  },
                                  save: { model.saveNotionToken($0) },
                                  remove: model.notionTokenSource == .keychain ? { model.removeNotionToken() } : nil,
                                  editing: $editingNotionToken)
                }
                if let error = model.notionTokenError { Text(error).foregroundStyle(Color.errorText) }
                Text(tr("在 Notion 里打开那个页面 → ··· → 连接 → 加上你的集成", "In Notion, open the page → ··· → Connections → add your integration"))
                    .font(BlockLayout.note).foregroundStyle(.secondary)
                LabeledContent(tr("页面或数据库链接", "Page or database link")) {
                    BlockField(title: tr("页面或数据库链接", "Page or database link"), text: $model.notionLink, prompt: "https://www.notion.so/…")
                        .onSubmit { model.testNotes() }
                }
                HStack {
                    Button(tr("测试", "Test")) { model.testNotes() }
                        .disabled(model.notesTestStatus == .running
                                  || (model.notionLink.trimmingCharacters(in: .whitespaces).isEmpty && model.config.notes.notion == nil))
                    switch model.notesTestStatus {
                    case .idle:
                        if let target = model.config.notes.notion {
                            Text(target.label(language: UIText.language)).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    case .running: ProgressView().controlSize(.small)
                    case let .passed(text): Text("✓ \(text)").foregroundStyle(Color.doneText).textSelection(.enabled)
                    case let .failed(text): Text("✗ \(text)").foregroundStyle(Color.errorText).textSelection(.enabled)
                    }
                }
            }
        }
        .disabled(!model.canSave)
    }

    private var sidebarContent: some View {
        VStack(spacing: 8) {
            SettingsSidebarSearch(sidebar: sidebar, submit: { pick(chosen) }, move: moveChoice)
            if typed.isEmpty { pageList } else { resultList }
        }
        .padding(.top, 8)
        .onChange(of: query) {
            chosen = 0
            follow(results)
            if !typed.isEmpty { AIConfigSession.prewarmIfDue() }
        }
    }

    private var resultList: some View {
        let results = self.results
        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(results.enumerated()), id: \.offset) { index, result in
                    resultRow(index) {
                        VStack(alignment: .leading, spacing: 1) {
                            switch result {
                            case let .spot(spot):
                                Text(spot.title).lineLimit(1)
                                Text(spot.page.place).font(.caption).foregroundStyle(Color.quietOnSidebarGlass)
                            case let .builtin(command):
                                Text(BuiltinText.title(of: command)).lineLimit(1)
                                Text(SettingsSearchResult.place(of: command, model.config, plugins: model.plugins.map(\.name)))
                                    .font(.caption).foregroundStyle(Color.quietOnSidebarGlass)
                            }
                        }
                    }
                }
                if results.isEmpty {
                    Text(tr("没有匹配的设置", "No matching settings")).font(.callout).foregroundStyle(Color.quietOnSidebarGlass)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                }
                resultRow(results.count) {
                    Label(tr("修改：\(typed)", "Change: \(typed)"), systemImage: "wand.and.stars").lineLimit(2)
                }
                .help(tr("让 AI 按你写的改设置，先预览再应用", "Asks the AI to change the settings as you wrote, with a preview before anything is applied"))
            }
            .padding(.horizontal, 10)
        }
    }

    private func packDialogs(_ content: some View) -> some View {
        content
        .confirmationDialog(packToRemove.map { tr("也移除\($0.name.text(chinese: true))语言包？", "Also remove the \($0.name.en) language pack?") } ?? "",
                            isPresented: Binding(get: { packToRemove != nil }, set: { if !$0 { packToRemove = nil } })) {
            Button(tr("移除语言包", "Remove Pack"), role: .destructive) {
                if let pack = packToRemove { packs.remove(pack) }
                packToRemove = nil
            }
            Button(tr("保留", "Keep"), role: .cancel) { packToRemove = nil }
        } message: {
            if let pack = packToRemove {
                Text(tr("占用 \(packs.sizeText(pack))；以后用 ＋ 加回来时要重新下载。",
                        "It takes \(packs.sizeText(pack)); adding the language back with + downloads it again.") + packs.addOnsRemoved(with: pack))
            }
        }
        .confirmationDialog(packToDelete.map { tr("移除\($0.name.text(chinese: true))语言包？", "Remove the \($0.name.en) language pack?") } ?? "",
                            isPresented: Binding(get: { packToDelete != nil }, set: { if !$0 { packToDelete = nil } })) {
            Button(tr("移除语言包", "Remove Pack"), role: .destructive) {
                if let pack = packToDelete { deletePack(pack) }
                packToDelete = nil
            }
            Button(tr("取消", "Cancel"), role: .cancel) { packToDelete = nil }
        } message: {
            if let pack = packToDelete {
                Text(tr("\(pack.name.text(chinese: true))也会从输入语言里移除。占用 \(packs.sizeText(pack))；以后用 ＋ 加回来时要重新下载。",
                        "\(pack.name.en) is removed from your input languages too. It takes \(packs.sizeText(pack)); adding it back with + downloads it again.") + packs.addOnsRemoved(with: pack))
            }
        }
    }

    var body: some View {
        settings.overlay {
            if let keySheetShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    KeySheet(model: model, provider: keySheetShown) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 70)
                }
            } else if troubleshootShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    TroubleshootSheet(assistant: assistant) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 50)
                }
            } else if learnedShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    LearnedSheet(model: model) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 70)
                }
            }
        }
    }

    @ViewBuilder private var detail: some View {
        switch page {
        case .week: WeekStatsPage { leave(to: .general) }.id(pageID)
        case .commands: commandsPage.id(pageID)
        case .common: packDialogs(typingPage.id(pageID))
        default: formPage
        }
    }

    private var formPage: some View {
        ScrollViewReader { proxy in
            followingSpot(proxy) {
                packDialogs(Form {
                    pageHeading
                    loadErrorSection
                    ProblemBanners(assistant: assistant, page: page)
                    ChangeCard(assistant: assistant)
                    pageContent
                }
                .formStyle(BlockFormStyle()))
            }
            .id(pageID)
        }
    }

    func followingSpot(_ proxy: ScrollViewProxy, @ViewBuilder _ content: () -> some View) -> some View {
        content()
            .onAppear { scroll(proxy) }
            .onChange(of: model.spotIDs) { scroll(proxy) }
            .onChange(of: model.route.aiCommand) { scroll(proxy) }
    }

    private var settings: some View {
        NavigationSplitView {
            sidebarContent.modifier(SettingsSidebarColumn(sidebar: sidebar)).background(SettingsGlass(sidebar: true).ignoresSafeArea())
        } detail: {
            detail.background(SettingsGlass().ignoresSafeArea()).tint(.settingsSwitch)
        }
        .navigationSplitViewStyle(.balanced).magicKeyStage()
        .frame(minWidth: 760, idealWidth: 860, minHeight: 480, idealHeight: 720)
        .sheet(item: $commandEdit) { edit in
            CommandEditor(edit: edit, others: model.otherCommands(than: edit.original),
                          plugins: model.plugins.map(\.name), unread: model.config.unreadCustomCommandNames, config: model.config,
                          refreshNow: { model.refreshNow(command: $0) }) { command in
                model.saveCommand(command, editing: edit.original, shown: edit.original == nil ? nil : edit.command)
            }
        }
        .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                            isPresented: Binding(get: { commandToDelete != nil }, set: { if !$0 { commandToDelete = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let command = commandToDelete { model.deleteCommand(named: command.name, shown: command) }
                commandToDelete = nil
            }
        } message: {
            if let command = commandToDelete { Text(command.shownName(trigger: model.config.commandPrefix)) }
        }
        .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                            isPresented: Binding(get: { refusedToDelete != nil }, set: { if !$0 { refusedToDelete = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let refused = refusedToDelete { model.deleteRefusedCommand(refused) }
                refusedToDelete = nil
            }
        } message: {
            if let refused = refusedToDelete { Text(model.config.commandPrefix + (refused.name ?? "?")) }
        }
        .onChange(of: model.config.awsProfile) { model.save() }
        .onChange(of: model.config.provider) {
            customProviderModel = false
            editingKey = nil
            model.save()
        }
        .onChange(of: model.config.maxTokens) { model.save() }
        .onChange(of: model.config.temperature) { model.save() }
        .onChange(of: model.config.timeoutSeconds) { model.save() }
        .onChange(of: model.config.defaultInput) { model.save() }
        .onChange(of: model.config.outputLanguage) { model.save() }
        .onChange(of: model.config.outputLanguages) { model.save() }
        .onChange(of: model.config.inputLanguages) {
            model.save()
            leaveRemovedLanguage()
        }
        .onChange(of: model.config.keyboardLayouts) { model.save() }
        .onChange(of: model.config.codingLanguage) {
            model.save()
            leaveRemovedLanguage()
        }
        .onChange(of: model.config.improveTranslates) { model.save() }
        .onChange(of: model.config.voiceInput) { model.save() }
        .onChange(of: model.config.useSelection) { model.save() }
        .onChange(of: model.config.actionKey) { model.save() }
        .onChange(of: model.config.commandTrigger) { model.save() }
        .onChange(of: model.config.claudeInBackground) { model.save() }
        .onChange(of: model.config.agent) { model.save() }
        .onChange(of: model.config.agentCommand) { model.save() }
        .onChange(of: model.config.agentPageContext) { model.save() }
        .onChange(of: model.config.rememberQuestions) { model.save() }
        .onChange(of: model.config.typeOut) { model.save() }
        .onChange(of: model.config.typeOutRate) { model.save() }
        .onChange(of: model.config.typeOutVaries) { model.save() }
        .onChange(of: model.config.typeOutMistakes) { model.save() }
        .onChange(of: model.config.switchKey) { model.save() }
        .onChange(of: model.config.textReplacements) { model.save() }
        .onChange(of: model.config.findRaycastScripts) {
            model.save()
            model.refreshExtensionsInBackground(discover: model.config.findRaycastScripts)
        }
        .onChange(of: page) {
            if page.listsScripts { model.refreshExtensionsInBackground(discover: true) }
            if let spot = model.spot, spot.destination != page { model.spot = nil }
            model.tuckAgain()
            model.collapseLists()
        }
        .onChange(of: model.config.customCommands) { model.refreshExtensionsInBackground() }
        .onChange(of: model.config.notes) { model.refreshNotesFolder() }
        .onAppear { shown() }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESettingsReopened).receive(on: RunLoop.main)) { note in
            page = (note.userInfo?["page"] as? String).flatMap(SettingsPage.init(rawValue:)) ?? Self.firstPage
            (model.route, model.commandsPlace) = (SettingsRoute(), CommandShelfPlace())
            sidebar.endSearch()
            (chosen, openChip) = (0, nil)
            (editingKey, keySheet, editingNotionToken) = (nil, nil, false)
            (commandEdit, commandToDelete, refusedToDelete) = (nil, nil, nil)
            (customModel, customProviderModel, troubleshooting, showsOtherFolders) = (false, false, false, false)
            (aiMore, foldersAndSources) = (SettingsDisclosure(), SettingsDisclosure())
            (packToRemove, packToDelete) = (nil, nil)
            shown()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { note in
            model.windowBecameKey(note.object)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).receive(on: RunLoop.main)) { _ in
            assistant.dropStalePreview()
            assistant.probe()
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEShowSettingsPage).receive(on: RunLoop.main)) { note in
            if let raw = note.userInfo?["page"] as? String, let shown = SettingsPage(rawValue: raw) {
                model.route = SettingsRoute()
                page = shown
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEConfigChanged).receive(on: RunLoop.main)) { _ in
            model.reloadIfChangedOffMain { MagicChordStatus.shared.recheck(model: model) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEFocusAPIKey).receive(on: RunLoop.main)) { note in
            page = .ai
            model.reloadIfChangedOffMain(showingKeyOf: note) { provider, inUse in
                if inUse {
                    if !showsConnectionInline { page = .connection }
                    DispatchQueue.main.async { editingKey = provider }
                } else if provider.needsKey {
                    keySheet = KeySheetRequest(provider: provider)
                }
            }
        }
        .sheet(item: $keySheet) { request in
            KeySheet(model: model, provider: request.provider) { keySheet = nil }
        }
        .sheet(isPresented: $troubleshooting) {
            TroubleshootSheet(assistant: assistant) { troubleshooting = false }
        }
        .onDisappear { model.save() }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        let ids = model.spot?.destination == page ? model.spotIDs : model.route.aiCommand.map { [AnyHashable($0)] } ?? []
        guard !ids.isEmpty else { return }
        DispatchQueue.main.async { withAnimation { for id in ids { proxy.scrollTo(id, anchor: .center) } } }
    }

    static var version: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var commandsSummary: String {
        let languages = model.config.inputLanguages.map { SessionText.inputName($0, language: UIText.language, chinese: model.config.typedChinese) }
            .joined(separator: tr("、", ", "))
        return model.config.magicChord.map { MagicKeyText.commandsSummary(languages: languages, chord: $0, language: UIText.language) }
            ?? tr("平时就是普通输入法：\(languages)。别的事，在行首打 @，再打你想做的事。",
                  "A regular input method: \(languages). For everything else, type @ at the start of a line and say what you want.").replacingOccurrences(of: "@", with: model.config.commandTrigger)
    }

    static func rateLabel(_ rate: Double) -> String { TypeOut.label(rate: rate) }

    static func roundedRate(_ rate: Double) -> Double { TypeOut.rounded(rate: rate) }

    static func actionKeyNote(_ key: ActionKey, trigger: String) -> String {
        UIText.$scopedCommandTrigger.withValue(trigger) { UIText.actionKeyNote(key) }
    }

    @ViewBuilder
    var bedrockSettings: some View {
        BlockPicker(tr("模型", "Model"), selection: modelSelection) {
            ForEach(SuggestedModel.all) { m in
                Text(m.title + tr("　", "  ") + m.note).tag(m.id)
            }
            Text(tr("自定义…", "Custom…")).tag("custom")
        }.settingsRow(.model, shown: model.spot)
        if customModel || !SuggestedModel.all.contains(where: { $0.id == model.config.modelId }) {
            LabeledContent(Self.modelIDTitle) {
                BlockField(title: Self.modelIDTitle, text: modelIdBinding, prompt: tr("例如 ", "e.g. ") + "us.anthropic.claude-haiku-4-5-20251001-v1:0")
                    .onSubmit { model.save() }
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            AWSProfilePicker(selection: $model.config.awsProfile, names: model.profiles, shownAs: model.profileShownAs, aws: model.aws)
            AWSProfileStatusRow(profile: model.config.awsProfile, aws: model.aws, shownAs: model.profileShownAs, modelSent: model.bedrockModelSent)
        }.settingsRow(.awsProfile, shown: model.spot)
        let region = tr("区域", "Region")
        LabeledContent(region) {
            BlockField(title: region, text: regionBinding, prompt: tr("留空用 profile 的区域（\(model.profileRegion)）",
                                                               "Empty: the profile's region (\(model.profileRegion))"))
                .onSubmit { model.save() }
        }
    }
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    private(set) var window: NSWindow?
    private var model: SettingsModel?
    private var closing: NSObjectProtocol?

    static var title: String { tr("AllInOneIME 设置", "AllInOneIME Settings") }

    func updateTitle() { window?.title = Self.title }

    func programsFound() { model?.objectWillChange.send() }

    var isVisible: Bool { window?.isVisible == true }

    func saveOnQuit() -> (@Sendable () -> Void)? { model?.saveOnQuit() }

    func show(page asked: SettingsPage, spot: SettingsSpot? = nil, card: AIChoice? = nil, activating: Bool = false) {
        let page = spot?.destination ?? asked
        settings.route = SettingsRoute()
        show(opening: page, activating: activating)
        model?.point(at: spot, card: card)
        NotificationCenter.default.post(name: .allInOneIMEShowSettingsPage, object: nil,
                                        userInfo: ["page": page.rawValue])
    }

    var spot: SettingsSpot? { model?.spot }

    func show(activating: Bool = false) { show(opening: nil, activating: activating) }

    var settings: SettingsModel {
        if let model, model.configURL == Config.defaultURL { return model }
        let model = OffMainPublishLog.watched(SettingsModel())
        self.model = model
        return model
    }

    static func makeWindow(_ model: SettingsModel, page: SettingsPage?, assistant: AssistantModel? = nil,
                           sidebar: SettingsSidebarModel) -> NSWindow {
        let host = NSHostingController(rootView: SettingsView(model: model, page: page, assistant: assistant, sidebar: sidebar))
        let window = NSWindow(contentViewController: host)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        SettingsSidebarToggle.add(to: window, settings: model, sidebar: sidebar)
        return window
    }

    private func show(opening page: SettingsPage?, activating: Bool = false) {
        AgentAvailability.forget()
        if let window, let model, !window.isVisible, model.configURL == Config.defaultURL {
            model.reopened()
            readAgain(model)
            AssistantModel.shared.showsFine = false
            window.title = Self.title
            NotificationCenter.default.post(name: .allInOneIMESettingsReopened, object: nil,
                                            userInfo: page.map { ["page": $0.rawValue] } ?? [:])
        } else if window?.isVisible != true {
            window?.close()
            let model = settings
            readAgain(model)
            AssistantModel.shared.showsFine = false
            let window = Self.makeWindow(model, page: page, sidebar: .shared)
            if let closing { NotificationCenter.default.removeObserver(closing) }
            closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                             queue: .main) { _ in
                MainActor.assumeIsolated { model.save() }
            }
            let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
            window.setContentSize(NSSize(width: 880, height: min(760, visible - 60)))
            window.center()
            self.window = window
        }
        EditMenu.install()
        if activating { NSApp.activate(ignoringOtherApps: true) } else { NSApp.activate() }
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

extension SettingsView {
    @ViewBuilder var scriptExtensionNotes: some View {
        ForEach(model.skippedExtensions, id: \.self) { skipped in
            let file = skipped.file.lastPathComponent == ExtensionBundle.manifestName
                ? skipped.file.deletingLastPathComponent().lastPathComponent + "/" + skipped.file.lastPathComponent
                : skipped.file.lastPathComponent
            Label(tr("没有加载 \(file)：", "Not loaded, \(file): ") + UIText.describe(skipped.problem, file: skipped.file),
                  systemImage: "exclamationmark.triangle")
                .font(BlockLayout.note).foregroundStyle(Color.warningText)
        }
        if model.extensionIndex.commands.isEmpty, model.skippedExtensions.isEmpty {
            Text(tr("还没有扩展。把脚本、扩展包或 Raycast 的脚本命令放进「文件夹和来源」里的文件夹就行。",
                    "No extensions yet. Put scripts, extension bundles or Raycast Script Commands in a folder under “Folders and sources”."))
                .font(BlockLayout.note).foregroundStyle(Color.quietText)
        }
        if let error = model.extensionError { Text(error).foregroundStyle(Color.errorText) }
    }
}

struct PreferenceField: View {
    let preference: ExtensionBundle.Preference
    let value: String
    let saved: Bool
    let save: (String) -> Void
    var ending: String? = nil
    let remove: () -> Void
    @State private var text = ""
    @State private var edited = false
    @State private var editingPassword = false
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            switch preference.kind {
            case .checkbox:
                Toggle("", isOn: Binding(get: { value == "true" }, set: { save($0 ? "true" : "false") })).labelsHidden().toggleStyle(.settingsSwitch).controlSize(.small)
            case .dropdown:
                Picker("", selection: Binding(get: { value }, set: { save($0) })) {
                    ForEach(preference.choices, id: \.value) { Text($0.title).tag($0.value) }
                }
                .labelsHidden().frame(maxWidth: 220)
            case .password:
                KeyRowContent(state: saved ? .saved(ending: ending) : .missing, missing: tr("还没有设置", "Not set yet"),
                              prompt: tr("粘贴", "Paste it"),
                              removeTitle: { everywhere in
                                  everywhere ? tr("从你所有的 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from all your Macs?")
                                      : tr("从这台 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from this Mac?")
                              },
                              save: save, remove: remove, editing: $editingPassword)
                    .frame(maxWidth: 360)
            case .textfield:
                TextField("", text: Binding(get: { text }, set: { if $0 != text { text = $0; edited = true } }),
                          prompt: preference.defaultValue.map { Text($0) })
                    .labelsHidden().focused($focused)
                    .onSubmit(commitText)
                    .onChange(of: focused) { if !focused { commitText() } }
                    .onAppear { text = value }
                    .onChange(of: value) { if !edited { text = value } }
                    .frame(maxWidth: 220)
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(preference.title + (preference.required ? " *" : ""))
                if let description = preference.description {
                    Text(description).font(BlockLayout.note).foregroundStyle(Color.quietText)
                }
            }
        }
    }

    private func commitText() {
        guard edited else { return }
        edited = false
        if text != value { save(text) }
    }
}

extension SettingsView {
    func removeRefusedButton(_ refused: CustomCommand.Refused) -> some View {
        Button(tr("移除…", "Remove…")) { refusedToDelete = refused }.disabled(!model.canSave)
    }
}

struct OwnCommandsFooter: View {
    let config: Config

    var body: some View {
        ChordText(config.magicChord.map { MagicKeyText.customCommandsFooter(chord: $0, language: UIText.language) }
                    ?? tr("保存后，在任意输入框开头打 @ 加名字就能用，和 @improve 一样。",
                          "Once saved, type @ and its name at the start of any text field, like @improve.")
                        .replacingOccurrences(of: "@", with: config.commandTrigger), style: .caption1)
            .foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }
}
