import AllInOneIMECore
import SwiftUI

struct SuggestionsSection: View {
    @ObservedObject var model: SettingsModel
    @State private var more = SettingsDisclosure()

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.config.suggestions != false }, set: { model.setSuggestions($0) })) {
                titled(.suggestions)
            }
            .settingsRow(.suggestions, shown: model.spot)
            DisclosureGroup(
                isExpanded: Binding(
                    get: { more.isExpanded(opensByItself: Self.opensByItself(model.config, spot: model.spot)) },
                    set: { more.click($0) })
            ) {
                SuggestionsInsertPicker(model: model)
                    .settingsRow(.suggestionsInsert, shown: model.spot)
                AppInsertsList(model: model)
            } label: {
                Text(tr("更多…", "More…", key: "settings.more"))
            }
            .disclosureGroupStyle(RowDisclosureStyle())
        } header: {
            SectionTitle(tr("建议", "Suggestions"), icon: SettingsPage.suggestions.icon)
        }
        .disabled(!model.canSave)
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESettingsReopened).receive(on: RunLoop.main)) { _ in more.reset() }
        .onChange(of: model.spot, initial: true) { if model.spot == .suggestionsInsert || model.spot == .appInserts { more.reset() } }
    }

    static func opensByItself(_ config: Config, spot: SettingsSpot?) -> Bool {
        config.suggestionsInsert != nil || config.appProfiles.values.contains { $0.insertChoice != nil }
            || spot == .suggestionsInsert || spot == .appInserts
    }
}

struct SuggestionsInsertPicker: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if let kept = model.config.suggestionsInsert, !SuggestionsInsert.offered.contains(kept) {
            RestoreDefaultRow(
                title: SettingsSpot.suggestionsInsert.title + tr("：", ": ") + kept.label,
                note: SuggestionsInsert.notOffered
            ) { model.setSuggestionsInsert(nil) }
        } else {
            Picker(selection: Binding(get: { model.config.suggestionsInsert }, set: { model.setSuggestionsInsert($0) })) {
                Text(tr("默认", "Default")).tag(SuggestionsInsert?.none)
                ForEach(SuggestionsInsert.offered, id: \.self) { insert in Text(insert.label).tag(SuggestionsInsert?.some(insert)) }
            } label: {
                titled(.suggestionsInsert)
            }
        }
    }
}

extension SuggestionsInsert {
    static var notOffered: String {
        tr("现在不能再选它了；默认用插件或命令自己定的。", "It can't be chosen any more; by default each plugin or command says what goes in.")
    }
}

struct AppInsertsList: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        let apps = model.appInsertApps
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                titled(.appInserts)
                Spacer()
                AddAppMenu(model: model, has: { $0.insertChoice != nil }) { app in
                    model.setInsertChoice(.insert(AppInsertsList.added(everywhere: model.config.suggestionsInsert)), for: app)
                }
            }
            ForEach(apps, id: \.self) { app in row(app) }
        }
        .settingsRow(.appInserts, shown: model.spot)
    }

    static func added(everywhere: SuggestionsInsert?) -> SuggestionsInsert {
        everywhere == .titleAndLink ? .title : .titleAndLink
    }

    private func row(_ app: String) -> some View {
        let own = model.config.profile(for: app)?.insertChoice
        return HStack {
            AppLabel(app: app)
            Spacer()
            if let own, !AppInsertChoice.offered.contains(own) {
                Text(own.label).foregroundStyle(.secondary).help(SuggestionsInsert.notOffered)
                Button(tr("恢复默认", "Restore Default")) { model.setInsertChoice(nil, for: app) }
            } else {
                Picker("", selection: Binding(get: { own ?? .insert(.title) }, set: { model.setInsertChoice($0, for: app) })) {
                    ForEach(AppInsertChoice.offered, id: \.self) { choice in Text(choice.label).tag(choice) }
                }
                .labelsHidden().fixedSize()
                Button(tr("移除", "Remove")) { model.setInsertChoice(nil, for: app) }
            }
        }
        .padding(.leading, 4)
    }
}

extension SettingsModel {
    var appInsertApps: [String] { appsWith { $0.insertChoice != nil } }

    func setInsertChoice(_ choice: AppInsertChoice?, for app: String) {
        changeProfile(app) { $0.insertChoice = choice }
    }
}
