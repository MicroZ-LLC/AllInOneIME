import AllInOneIMECore
import SwiftUI

extension SettingsView {
    var pageID: String {
        let key = model.config.magicChord.map { "\($0)" } ?? model.config.commandTrigger
        let input = page == .language ? "-\(shownInput.rawValue)" : ""
        return "\(page.rawValue)\(input)-\(UIText.language)" + (page == .common ? "" : "-\(key)")
    }

    @ViewBuilder var pageContent: some View {
        switch page {
        case .week, .commands: EmptyView()
        case .common:
            ForEach(SettingsPage.commonSections, id: \.self) { section in commonSection(section) }
        case .ai:
            providerSection
            if let agent = model.config.questionSessionAgent { MCPServersSection(model: model, agent: agent) }
            requestSection
        case .privacy: PrivacySection(model: model)
        case .general: generalSections
        case .language:
            GroupTitle(group: page, title: InputLinkRow.title(shownInput, model.config)) { leave(to: .common) }
            inputOptions(shownInput)
        case .words:
            GroupTitle(group: page, parent: model.config.inputLanguages.contains(.chinese) ? .language : .common, back: leaveWords)
            wordsSections
        case .aiCommands:
            GroupTitle(group: page, back: backToCommands)
            aiCommandsSection
        case .agent:
            GroupTitle(group: page, back: backToCommands)
            AgentSettingsPage(model: model)
        case .notes:
            GroupTitle(group: page, back: backToCommands)
            notesSection
        }
    }

    @ViewBuilder private func commonSection(_ section: CommonSection) -> some View {
        switch section {
        case .magicKey:
            MagicKeyCard(model: model)
            if model.shows(.actionKey) { Section { actionKeyRow }.disabled(!model.canSave) }
        case .input: inputSection
        case .commands:
            Section { outputLanguagesRow }.disabled(!model.canSave)
        case .clipboard: ClipboardHistorySection(model: model, showsTitle: false)
        case .autocomplete: autocompleteSection
        }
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

struct GroupTitle: View {
    let group: SettingsPage
    var title: String?
    var parent: SettingsPage?
    let back: () -> Void

    var body: some View {
        let parent = self.parent ?? group.parent ?? .common
        Section {} header: {
            HStack(spacing: 8) {
                BackButton(page: parent, label: BackButton.to(parent), action: back)
                LightTile(group.icon, size: 22)
                Text(title ?? group.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                Spacer()
            }
            .padding(.top, 4)
        }
    }
}

struct SettingsLinkRow: View {
    let title: String
    let note: String?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let note { Text(note).font(.callout).foregroundStyle(Color.quietText).lineLimit(1) }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, note].compactMap { $0 }.joined(separator: tr("：", ": ")))
    }
}
