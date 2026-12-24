import AllInOneIMECore
import SwiftUI

extension SettingsView {
    var pageID: String {
        let key = model.config.magicChord.map { "\($0)" } ?? model.config.commandTrigger
        return "\(page.rawValue)-\(UIText.language)" + (page == .common ? "" : "-\(key)")
    }

    @ViewBuilder var pageContent: some View {
        switch page {
        case .week, .commands: EmptyView()
        case .common:
            ForEach(SettingsPage.commonSections, id: \.self) { section in commonSection(section) }
            Section {} footer: {
                Text(Self.moreFooter(SettingsPage.more.shownCount(model.config)))
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        case .ai:
            if model.route.cameFrom != nil { CommandsLink(back: backToCommands) }
            providerSection
            autocompleteDestinationSection
            if let agent = model.config.questionSessionAgent { MCPServersSection(model: model, agent: agent) }
            aiCommandsSection
            requestSection
        case .agent:
            GroupTitle(group: page, back: backToCommands)
            AgentSettingsPage(model: model)
        case .notes:
            GroupTitle(group: page, back: backToCommands)
            notesSection
        case .more:
            MoreSettingsIndex(config: model.config, issues: assistant.issues.map(\.element)) { page = $0 }
        case .about: aboutSection
        case .inputAndKeys, .suggestions, .privacy, .interface, .advanced:
            GroupTitle(group: page) { page = .more }
            groupContent
        }
    }

    @ViewBuilder private var autocompleteDestinationSection: some View {
        let reason = model.autocompleteState.reason
        if model.config.autocomplete, reason != .signIn || model.config.ai.agent != nil, let asks = model.autocompleteConfig, case .cloud = Autocomplete.route(asks),
           let destination = AutocompleteSwitch.destination(asks) {
            Section { titled(SettingsSpot.autocomplete.title, destination) }
        }
    }

    @ViewBuilder private func commonSection(_ section: CommonSection) -> some View {
        switch section {
        case .request: CommonRequestSection(assistant: assistant)
        case .magicKey: MagicKeyCard(model: model)
        case .input: inputSection
        case .commands:
            Section { outputLanguagesRow }.disabled(!model.canSave)
        case .clipboard: ClipboardHistorySection(model: model, showsTitle: false)
        case .autocomplete: autocompleteSection
        }
    }

    @ViewBuilder private var groupContent: some View {
        switch page {
        case .inputAndKeys:
            ForEach(model.config.inputs, id: \.self) { input in inputOptions(input) }
            Section { actionKeyRow }.disabled(!model.canSave)
        case .suggestions:
            SuggestionsSection(model: model)
        case .privacy:
            PrivacySection(model: model)
        case .interface:
            appearanceSection
            ICloudSyncSection(model: model)
        case .advanced:
            typeOutSection
            typingSection
            PreviousAppSettingsSection(model: model)
            filesSection
        default: EmptyView()
        }
    }

    static func moreFooter(_ count: Int) -> String {
        tr("另外 \(count) 项在「更多设置」里。", "\(count) more settings are in More Settings.")
    }
}

struct CommonRequestSection: View {
    @ObservedObject var assistant: AssistantModel
    @State private var text = ""

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("", text: $text,
                          prompt: Text(tr("想改什么，直接说，例如：翻译成英文和日语，候选竖排",
                                          "Say what to change, e.g. translate into English and Japanese, candidates in a column")))
                    .textFieldStyle(.plain)
                    .labelsHidden()
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onSubmit(send)
                    .accessibilityLabel(tr("想改什么，直接说", "Say what to change"))
            }
            .padding(.vertical, 2)
        }
    }

    private func send() {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        assistant.request = typed
        assistant.sendRequest()
        text = ""
    }
}

struct GroupTitle: View {
    let group: SettingsPage
    let back: () -> Void

    var body: some View {
        Section {} header: {
            HStack(spacing: 8) {
                BackButton(page: group.parent ?? .more,
                           label: group.parent == .commands ? BackButton.toCommands : tr("返回更多设置", "Back to More Settings"), action: back)
                IconTile(icon: group.icon, size: 22)
                Text(group.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                Spacer()
            }
            .padding(.top, 4)
        }
    }
}

struct CommandsLink: View {
    let back: () -> Void

    var body: some View {
        Section {} header: {
            Button(action: back) { Label(SettingsPage.commands.title, systemImage: "chevron.left") }
                .buttonStyle(.borderless)
                .accessibilityLabel(BackButton.toCommands)
        }
    }
}

struct MoreSettingsIndex: View {
    let config: Config
    let issues: [Doctor.Finding]
    let open: (SettingsPage) -> Void

    var body: some View {
        Section {
            ForEach(SettingsPage.groups) { group in
                let shown = group.spots.filter { $0.isShown(config) }
                let worst = issues.filter { SettingsPage.of($0.area) == group }.map(\.status).min()
                Button { open(group) } label: {
                    HStack(spacing: 10) {
                        IconTile(icon: group.icon, size: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.title).foregroundStyle(.primary)
                            Text(shown.map(\.title).joined(separator: tr("、", ", ")))
                                .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                        }
                        Spacer(minLength: 8)
                        if let worst {
                            Circle().fill(TroubleshootSheet.color(worst)).frame(width: 8, height: 8).accessibilityHidden(true)
                        }
                        Text("\(shown.count)").foregroundStyle(.secondary).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(group.title + tr("：", ": ") + tr("\(shown.count) 项", "\(shown.count) settings"))
            }
        } header: {
            SectionTitle(SettingsPage.more.title, icon: SettingsPage.more.icon)
        }
    }
}
