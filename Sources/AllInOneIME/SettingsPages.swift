import AllInOneIMECore
import SwiftUI

extension SettingsView {
    var pageID: String {
        let key = model.config.magicChord.map { "\($0)" } ?? model.config.commandTrigger
        let input = page == .language ? "-\(shownInput.rawValue)" : ""
        return "\(page.rawValue)\(input)-\(UIText.language)" + (page == .common ? "" : "-\(key)")
    }

    @ViewBuilder var pageHeading: some View {
        switch page {
        case .week, .commands, .common: EmptyView()
        case .ai: PageHeading(page: page, help: FeatureHelp(title: page.title, line: SettingsSpot.providerNote(cli: model.config.ai.agent != nil)))
        case .privacy, .general: PageHeading(page: page)
        case .language: GroupTitle(group: page, title: InputLinkRow.title(shownInput, model.config)) { leave(to: .common) }
        case .words: GroupTitle(group: page, parent: model.config.inputLanguages.contains(.chinese) ? .language : .common, back: leaveWords)
        case .aiCommands, .agent, .notes: GroupTitle(group: page, back: backToCommands)
        case .inputs, .candidates, .autocomplete, .voice, .clipboard, .connection, .updates, .advanced, .about, .scripts:
            GroupTitle(group: page) { leave(to: page.parent ?? .common) }
        }
    }

    @ViewBuilder var pageContent: some View {
        switch page {
        case .week, .commands, .common: EmptyView()
        case .ai: aiSections
        case .privacy: PrivacySection(model: model)
        case .general: generalSections
        case .inputs, .candidates, .autocomplete, .voice, .clipboard, .connection, .updates, .advanced, .about: detailSections
        case .language: inputOptions(shownInput)
        case .words: wordsSections
        case .aiCommands: aiCommandsSection
        case .agent: AgentSettingsPage(model: model)
        case .notes: notesSection
        case .scripts: scriptsSections
        }
    }

    @ViewBuilder private var detailSections: some View {
        switch page {
        case .inputs: inputSection
        case .candidates: BlockSection { CandidatePanelRows(model: model) }.disabled(!model.canSave)
        case .autocomplete: autocompleteSection
        case .voice: BlockSection { VoiceInputRows(model: model) }.disabled(!model.canSave)
        case .clipboard: ClipboardHistorySection(model: model)
        case .connection: connectionSections
        case .updates:
            UpdateSection(updates: .shared, model: model).settingsRow(.updates, shown: model.spot)
            InstallIDSection(model: model)
        case .advanced: advancedSections
        case .about: versionSection
        default: EmptyView()
        }
    }

    @ViewBuilder private var aiSections: some View {
        providerSection
        if !showsConnectionInline || connectionHoldsMore {
            BlockSection { SettingsLinkRow(title: SettingsPage.connection.title, note: nil, value: modelInUse) { leave(to: .connection) } }
        }
    }

    private var connectionHoldsMore: Bool { model.config.questionSessionAgent != nil || changesRequest }

    private var modelInUse: String? {
        guard SettingsSpot.model.isShown(model.config), let provider = model.config.ai.provider else { return nil }
        let id = model.config.settings(for: provider).model
        let known = provider == .bedrock ? SuggestedModel.all : SuggestedModel.suggested(for: provider)
        return known.first { $0.id == id }?.title ?? id
    }

    var showsConnectionInline: Bool {
        page == .ai && !model.aiCards.choosing && model.aiFacts.status(model.config.ai, config: model.config).isProblem
    }

    @ViewBuilder private var connectionSections: some View {
        BlockSection { connectionRows }.disabled(!model.canSave).onAppear { model.aiPageShown() }
        if let agent = model.config.questionSessionAgent {
            MCPServersSection(model: model, agent: agent).settingsRow(.mcpServers, shown: model.spot)
        }
        requestSection
    }
}

extension SettingsModel {
    func shows(_ spot: SettingsSpot) -> Bool {
        !spot.isTucked(config) || untucked.contains(spot)
    }

    func tuckAgain() {
        let shown = Set(SettingsSpot.allCases.filter { !$0.isTucked(config) || $0 == spot })
        if untucked != shown { untucked = shown }
    }

    func setFuzzy(_ id: String, on: Bool) {
        setFuzzyPinyin(on ? config.fuzzyPinyin + [id] : config.fuzzyPinyin.filter { $0 != id })
    }

    func keepShown(_ spot: SettingsSpot?) {
        if let spot, !untucked.contains(spot) { untucked.insert(spot) }
    }
}

struct PageHeading: View {
    let page: SettingsPage
    var help: FeatureHelp?

    var body: some View {
        HStack(spacing: 4) {
            PageTitle(page)
            if let help { HelpMark(help: help) }
        }
    }
}

struct GroupTitle: View {
    let group: SettingsPage
    var title: String?
    var parent: SettingsPage?
    let back: () -> Void

    var body: some View {
        let parent = self.parent ?? group.parent ?? .common
        HStack(spacing: 6) {
            BackButton(page: parent, label: BackButton.to(parent), action: back)
            Text(title ?? group.title).font(.system(size: 22, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(height: BlockLayout.titleHeight)
        .padding(.leading, -5)
    }
}

struct SettingsLinkRow: View {
    let title: String
    let note: String?
    var value: String?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let note { Text(note).font(.callout).foregroundStyle(Color.quietText).lineLimit(1) }
                }
                Spacer(minLength: 8)
                if let value { Text(value).foregroundStyle(Color.quietText).lineLimit(2).multilineTextAlignment(.trailing) }
                BlockChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, value, note].compactMap { $0 }.joined(separator: tr("：", ": ")))
    }
}
