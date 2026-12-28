import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import SwiftUI

struct LearnedRow: View {
    @ObservedObject var model: SettingsModel
    @State private var shown = false

    var body: some View {
        LabeledContent {
            Button(tr("学到的内容…", "Learned…")) { shown = true }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                titled(.learned)
                Text(model.learnedSummary.text + tr("，只存在这台 Mac 上", ", kept on this Mac only")).font(.callout).foregroundStyle(Color.quietText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsRow(.learned, shown: model.spot)
        .onAppear { model.refreshLearned() }
        .sheet(isPresented: $shown) {
            LearnedSheet(model: model) { shown = false }
        }
    }

    static func count(_ count: Int) -> String { LearnedSummary(rows: count, weekStats: false, keepsAnything: false).text }
}

extension SettingsModel {
    var lettersAsTyped: Int { LearnedShared.store.lettersAsTypedCount }

    func forgetLettersAsTyped() {
        LearnedShared.store.forgetLettersAsTyped()
        refreshLearned()
    }

    var learnedSummary: LearnedSummary {
        LearnedSummary(rows: learnedCount, weekStats: weekStatsKept, keepsAnything: LearnedShared.store.keepsAnything)
    }
}

struct LearnedSheet: View {
    @ObservedObject var model: SettingsModel
    let done: () -> Void

    static var nothing: String { LearnedRow.count(0) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle(isOn: $model.config.learnsEnglishWords) { titled(.learnEnglishWords) }
                        .onChange(of: model.config.learnsEnglishWords) { model.save() }
                }
                .disabled(!model.canSave)
                Section {
                    if model.learnedCount == 0 && !model.weekStatsKept {
                        Text(model.learnedSummary.withoutRows).foregroundStyle(.secondary)
                    }
                    ForEach(Array(model.learned.enumerated()), id: \.offset) { _, item in
                        LabeledContent {
                            Button(tr("忘掉", "Forget")) { model.forget(item) }
                        } label: {
                            Text(item.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ForEach(model.selectionOffApps, id: \.self) { app in
                        LabeledContent {
                            Button(tr("忘掉", "Forget")) { model.forgetSelectionOff(app) }
                        } label: {
                            Text(LearnedStore.selectionOffText(app) { AppNames.name(for: $0) ?? $0 }).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if model.lettersAsTyped > 0 {
                        LabeledContent {
                            Button(tr("忘掉", "Forget")) { model.forgetLettersAsTyped() }
                        } label: {
                            Text(LearnedStore.lettersAsTypedText(model.lettersAsTyped)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if model.weekStatsKept {
                        LabeledContent {
                            Button(tr("忘掉", "Forget")) { model.forgetWeekStats() }
                        } label: {
                            Text(WeekStatsText.learnedRow(language: UIText.language)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    SectionTitle(SettingsSpot.learned.title, icon: SettingsPage.privacy.icon)
                } footer: {
                    Text(tr("只存在这台 Mac 上，不同步：只有 App、输入、次数、模型、命令名、中英文之间加不加空格，和你原样上屏的 xswl 这样的字母（连续几次、什么时候）；不存你打的别的字。你从候选里删掉的字母也留在这里，免得再出现，直到你忘掉它们。忘掉的以后还会再学。",
                            "Kept on this Mac only, never synced: only apps, inputs, counts, models, command names, whether you space Chinese and English, and letters such as xswl that you put in as typed, with how often in a row and when; nothing else you type. Letters you remove from the candidates stay here too, so as not to come up again, until you forget them. What you forget can be learned again."))
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .modifier(SheetFormStyles())
            .scrollContentBackground(.hidden)
            HStack {
                Button(tr("全部忘掉", "Forget All")) { model.forgetAllLearned() }
                    .disabled(!model.learnedSummary.canForgetAll)
                Spacer()
                Button(tr("完成", "Done"), action: done).keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: 560, height: 420)
        .onAppear { model.refreshLearned() }
    }
}

@MainActor
enum LearnedSamples {
    static func store(in folder: URL) -> LearnedStore {
        let models = folder.appendingPathComponent("unsupported-temperature.json"), kept = folder.appendingPathComponent("learned.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(["openai:o3-mini"]).write(to: models)
        try? Data(#"{"lettersAsTyped": {"xswl": {"inARow": 2, "last": 0}}}"#.utf8).write(to: kept)
        let autocomplete = AutocompleteStore()
        autocomplete.learn { learning in
            var stopped = Autocomplete.Learning.App()
            stopped.stopped = true
            learning.apps["com.apple.dt.xcode"] = stopped
        }
        let store = LearnedStore(file: kept, autocomplete: autocomplete, temperature: TemperatureSupport(file: models))
        for _ in 0..<2 { store.corrected("com.apple.mail", to: .language(.english)) }
        store.turnTyposOff(in: "com.apple.Terminal")
        let picks = (0..<42).map { SuggestionPick(plugin: "github", source: "issues", match: "#\(1200 + $0)") }
        _ = store.moveIn(typosOff: [], picks: picks)
        return store
    }
}
