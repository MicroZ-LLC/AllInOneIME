import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
final class AssistantModel: ObservableObject {
    static let shared = OffMainPublishLog.watched(AssistantModel())

    @Published var request = ""
    @Published private(set) var working = false
    @Published private(set) var preview: AIConfig.Preview?
    @Published private(set) var lines: [String] = []
    @Published private(set) var message: String?
    @Published private(set) var notice: String?
    @Published private(set) var applied: String?
    @Published private(set) var appliedWritesSettings = false
    @Published private(set) var undone: String?
    @Published private(set) var connection: String?

    @Published private(set) var findings: [Doctor.Finding] = []
    @Published private(set) var checking = false
    @Published var question = ""
    @Published private(set) var questionNote: String?
    @Published private(set) var explanation: String?
    @Published private(set) var recommended: [Doctor.Fix] = []
    @Published private(set) var checkingConnection = false
    @Published private(set) var copied: Int?
    @Published var showsFine = false

    private(set) var probes = 0
    private(set) var connectionTests = 0

    private var requestTask: Task<Void, Never>?
    private var requestNumber = 0
    private var checkTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var lastProbe: Date?, probedIn = UIText.language
    private var tested: (config: Config, keySaved: [Provider: Bool], connection: Doctor.Facts.Connection)?
    private var pendingReprobe = false
    private var previewConfig: Config?, previewSignedIn = false

    init() {}

    var canPreview: Bool { !request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !working }

    var canUndo: Bool {
        appliedWritesSettings && AIConfigSession.lastApplied?.canUndo(at: AIConfigSession.now()) == true
    }

    func sendRequest() {
        let typed = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        cancelRequest()
        clearOutcome()
        dismissPreview()
        let text = AIConfig.Text(language: UIText.language)
        let keys = AIConfig.droppingKeys(typed)
        if keys.dropped { request = keys.text.filter(\.isLetter).count < 2 ? "" : keys.text }
        if keys.dropped, keys.text.filter(\.isLetter).count < 2 {
            log.notice("assistant: a key typed into the request was dropped; nothing sent")
            message = text.droppedKey
            AIConfigSession.openKeyField(keys.provider ?? config().provider)
            return
        }
        let config = config()
        let models = AIConfigSession.knownModels()
        let service = AIConfigSession.service
        let showsAWS = service.onDevice || AIConfig.mentionsAWS(keys.text)
        log.notice("assistant: request sent (\(keys.text.count) chars, \(service.onDevice ? "on device" : "provider", privacy: .public))")
        working = true
        let number = requestNumber
        requestTask = Task { @MainActor [weak self] in
            let env = await AIConfigSession.environment(keys.text)
            let profiles = showsAWS ? await Task.detached { env.awsProfiles() }.value : []
            let context = AIConfigPrompt.Context(
                config: config, knownModels: models, awsProfiles: profiles, offeredProviders: env.offeredProviders,
                installedPacks: Set(Language.allCases.filter(env.packInstalled)), showsAWSProfile: showsAWS, apps: env.apps)
            let tools = AIConfigSession.tools(env)
            guard !Task.isCancelled else { return }
            let text = AIConfig.Text(language: env.language)
            do {
                let answer = try await service.ask(keys.text, context: context, tools: tools) { [weak self] provider in
                    await self?.sentInstead(provider, request: number, text: text)
                }
                guard let self, !Task.isCancelled, self.requestNumber == number else { return }
                self.working = false
                self.notice = answer.instead.map(text.sentInstead)
                self.show(answer: answer.text, env: env, droppedKey: (keys.dropped, keys.provider))
            } catch {
                guard let self, !Task.isCancelled, self.requestNumber == number else { return }
                log.error("assistant: the request failed: \(AllInOneIMEInputController.errorKind(error), privacy: .public)")
                self.working = false
                self.notice = nil
                self.message = UIText.describe(error)
            }
        }
    }

    private func sentInstead(_ provider: Provider, request number: Int, text: AIConfig.Text) {
        guard number == requestNumber else { return }
        log.notice("assistant: too long for the on-device model; sent to \(provider.rawValue, privacy: .public) instead")
        notice = text.sentInstead(provider)
    }

    private func show(answer: String, env: AIConfig.Environment, droppedKey: (dropped: Bool, provider: Provider?)) {
        let proposal = try? AIConfig.parse(answer)
        let config = config()
        let outcome =
            proposal.map { AIConfig.preview($0, config: config, environment: env, droppedKey: droppedKey) }
            ?? .failure(.notUnderstood)
        switch outcome {
        case let .success(preview):
            log.notice("assistant: \(preview.rows.count) rows, \(preview.edits.count) to apply")
            show(preview, env)
        case let .failure(failure):
            log.notice("assistant: no preview (\(String(describing: failure), privacy: .public))")
            message = AIConfig.failureLine(failure, proposal: proposal, config: config, environment: env)
        }
    }

    private func show(_ preview: AIConfig.Preview, _ env: AIConfig.Environment) {
        self.preview = preview
        (previewConfig, previewSignedIn) = (config(), env.hasKey(.hosted))
        lines = preview.rows.map { Self.line($0, language: env.language) }
    }

    static func line(_ row: AIConfig.Row, language: String) -> String {
        guard case let .needsKey(provider) = row.status, provider != .bedrock else { return row.text(language: language) }
        let t = InterfaceWords(language: language)
        let text =
            provider == .hosted
            ? t.tr("点「应用」后在「AI」里登录", "Apply opens AI to sign in")
            : t.tr("点「应用」后在「AI」里填（不会发给 AI）", "Apply opens AI to add it (never sent to the AI)")
        return row.label + t.tr("：", ": ") + text
    }

    static var droppedKeyNote: String {
        tr("别在这里打密钥：它没有发出去。密钥请在「AI」里填", "Don't type keys here: it wasn't sent. Add keys in AI.")
    }

    func cancelRequest() {
        requestTask?.cancel()
        requestTask = nil
        requestNumber += 1
        working = false
        notice = nil
    }

    func dismissPreview() {
        preview = nil
        lines = []
        previewConfig = nil
        notice = nil
    }

    func dropStalePreview() {
        guard preview != nil, let made = previewConfig, made != config() else { return }
        log.notice("assistant: the settings changed since the preview was made; it's dropped")
        dismissPreview()
    }

    func apply() {
        guard let preview, preview.canApply else { return }
        (self.preview, lines) = (nil, [])
        clearOutcome()
        let (edits, signsIn) = AutocompleteSwitch.writable(preview.edits, config(), signedIn: previewSignedIn)
        if !edits.isEmpty {
            do {
                let applied = try AIConfig.applying(edits, at: AIConfigSession.url, now: AIConfigSession.now())
                AIConfigSession.lastApplied = applied
                log.notice("assistant: \(applied.count) changes applied")
            } catch {
                log.error("assistant: couldn't write the settings: \(String(describing: error), privacy: .public)")
                message = tr("没有保存：", "Not saved: ") + UIText.describe(error)
                return
            }
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        }
        for action in preview.actions { DoctorSession.perform(action) }
        if preview.actions.contains(.resaveConfig) { NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil) }
        appliedWritesSettings = !edits.isEmpty
        applied =
            edits.isEmpty
            ? tr("已完成：", "Done: ") + preview.rows.filter { $0.action != nil }.map(\.label).joined(separator: tr("；", "; "))
            : Self.changed(edits.count) + Self.autocompleteOn(edits)
        if edits.isEmpty, preview.actions.isEmpty { applied = nil }
        if signsIn { AutocompleteSwitch.openSignIn() } else if let provider = preview.needsKey { AIConfigSession.openKeyField(provider) }
        if preview.changesProvider { testConnection() }
        DoctorSession.whenEnabled { [weak self] in self?.reprobe() }
    }

    static func changed(_ count: Int) -> String { AIConfig.Text(language: UIText.language).applied(count) }

    static func autocompleteOn(_ edits: [AIConfig.Edit]) -> String {
        guard edits.contains(.autocomplete(true)), let config = try? Config.load(from: AIConfigSession.url) else { return "" }
        return tr("。", ". ") + AutocompleteSwitch.words.destination(config)
    }

    private func testConnection() {
        connection = tr("正在测试连接…", "Testing the connection…")
        connectionTests += 1
        let url = AIConfigSession.url
        connectionTask?.cancel()
        connectionTask = Task { @MainActor [weak self] in
            let (ok, line) = await AIConfigSession.testConnection(url)
            guard let self, !Task.isCancelled else { return }
            self.connection = ok ? tr("✓ 连接正常：", "✓ Connection works: ") + line : tr("✗ 连接失败：", "✗ Connection failed: ") + line
        }
    }

    func undo() {
        let text = AIConfig.Text(language: UIText.language)
        defer {
            applied = nil
            appliedWritesSettings = false
            connection = nil
        }
        guard let last = AIConfigSession.lastApplied else {
            undone = text.nothingToUndo
            return
        }
        do {
            guard let report = try AIConfig.undoing(last, at: AIConfigSession.url, now: AIConfigSession.now()) else {
                AIConfigSession.lastApplied = nil
                undone = text.nothingToUndo
                return
            }
            AIConfigSession.lastApplied = nil
            log.notice("assistant: \(report.undone) changes undone, \(report.skipped.count) changed since and left as they are")
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            undone = text.undone(skipped: report.skipped)
        } catch {
            undone = tr("没能撤销：", "Couldn't undo: ") + UIText.describe(error)
        }
        reprobe()
    }

    private func clearOutcome() {
        message = nil
        notice = nil
        undone = nil
        connection = nil
        connectionTask?.cancel()
        if !canUndo {
            applied = nil
            appliedWritesSettings = false
        }
    }

    func dismissOutcome() {
        message = nil
        notice = nil
        undone = nil
        connection = nil
        applied = nil
        appliedWritesSettings = false
    }

    var showsChange: Bool {
        working || preview != nil || message != nil || applied != nil || undone != nil || notice != nil
    }

    func expireUndo() {
        if appliedWritesSettings, !canUndo {
            applied = nil
            appliedWritesSettings = false
            connection = nil
        }
    }

    func probe(now: Bool = false) {
        guard !checking, now || lastProbe.map({ Date().timeIntervalSince($0) > 2 }) ?? true else { return }
        run(connection: false)
    }

    func check() {
        checkTask?.cancel()
        checking = false
        run(connection: true)
    }

    func appearedInALanguage() { if probedIn != UIText.language { reprobe() } }

    private func reprobe() {
        guard !findings.isEmpty else { return }
        guard !checking else {
            pendingReprobe = true
            return
        }
        run(connection: false)
    }

    private func run(connection: Bool) {
        (checking, checkingConnection) = (true, connection)
        if !connection { pendingReprobe = false }
        (lastProbe, probedIn, probes) = (Date(), UIText.language, probes + 1)
        if connection {
            (explanation, recommended, questionNote) = (nil, [], nil)
            let keys = AIConfig.droppingKeys(self.question)
            if keys.dropped {
                self.question = keys.text.filter(\.isLetter).count < 2 ? "" : keys.text
                questionNote = Self.droppedKeyNote
                log.notice("assistant: a key typed into the question was dropped")
            }
        }
        let question = connection ? self.question.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let run = probes
        checkTask = Task { @MainActor [weak self] in
            let language = UIText.language
            var facts = await DoctorSession.probe { [weak self] partial in
                guard let self, !Task.isCancelled, self.probes == run else { return }
                self.findings = Doctor.findings(self.withTested(partial), language: language, keeping: self.findings).askingOnceToSignIn(
                    partial.config)
            }
            guard let self, !Task.isCancelled else { return }
            facts = self.withTested(facts)
            if connection, Doctor.canTestConnection(facts) {
                facts.connection = .running
                self.findings = Doctor.findings(facts, language: language).askingOnceToSignIn(facts.config)
                self.connectionTests += 1
                let url = AIConfigSession.url
                let outcome = try? await AIConfigService.withTimeout(DoctorSession.connectionTimeout) { @MainActor in
                    await AIConfigSession.testConnection(url)
                }
                guard !Task.isCancelled else { return }
                let seconds = Int(DoctorSession.connectionTimeout)
                facts.connection =
                    outcome.map { $0.ok ? .ok($0.line) : .failed($0.line) }
                    ?? .failed(tr("\(seconds) 秒内没有回应", "no answer within \(seconds) s"))
                if let config = facts.config { self.tested = (config, facts.keySaved, facts.connection) }
            }
            let findings = Doctor.findings(facts, language: language).askingOnceToSignIn(facts.config)
            self.findings = findings
            if !question.isEmpty {
                do {
                    let english = Doctor.findings(facts, chinese: false)
                    let answer = try await DoctorSession.service.ask(question, findings: english, config: facts.config ?? .default)
                    guard !Task.isCancelled else { return }
                    self.explanation = answer.explanation + (answer.onDevice ? "" : tr("（由你选的 AI 服务回答）", " (answered by your AI provider)"))
                    self.recommended = answer.fixes.compactMap { english.indices.contains($0) ? english[$0].fix : nil }
                } catch {
                    guard !Task.isCancelled else { return }
                    self.explanation = tr("没能问 AI：", "Couldn't ask the AI: ") + UIText.describe(error)
                }
            }
            let (problems, warnings) = (findings.filter { $0.status == .problem }.count, findings.filter { $0.status == .warning }.count)
            log.notice(
                "assistant: checks done (\(connection ? "with" : "without", privacy: .public) the connection): problems=\(problems) warnings=\(warnings)"
            )
            (self.checking, self.checkingConnection) = (false, false)
            if self.pendingReprobe {
                self.pendingReprobe = false
                self.run(connection: false)
            }
        }
    }

    private func withTested(_ facts: Doctor.Facts) -> Doctor.Facts {
        guard let tested, let config = facts.config, tested.config == config, tested.keySaved == facts.keySaved else { return facts }
        var facts = facts
        facts.connection = tested.connection
        return facts
    }

    var allFine: Bool { !findings.isEmpty && findings.allSatisfy { $0.status == .ok } }

    var issues: [(offset: Int, element: Doctor.Finding)] { findings.enumerated().filter { $0.element.status != .ok } }

    var fine: [(offset: Int, element: Doctor.Finding)] { findings.enumerated().filter { $0.element.status == .ok } }

    var fold: String? {
        let count = fine.count
        guard count > 0 else { return nil }
        return allFine ? tr("一切正常", "Everything looks good") : tr("另外 \(count) 项正常", "\(count) more look good")
    }

    func fix(_ index: Int) {
        guard findings.indices.contains(index), let fix = findings[index].fix else { return }
        switch fix {
        case .repairConfig, .resaveConfig:
            cancelRequest()
            clearOutcome()
            dismissPreview()
            working = true
            requestTask = Task { @MainActor [weak self] in
                let env = await AIConfigSession.environment("")
                guard let self, !Task.isCancelled else { return }
                self.working = false
                if let preview = Doctor.fixPreview([fix], config: self.config(), environment: env) {
                    self.show(preview, env)
                } else {
                    self.message = tr("没有要修的", "Nothing to fix")
                }
            }
            return
        case let .openKeyField(provider):
            AIConfigSession.openKeyField(provider)
        case .turnOnAutocomplete: AutocompleteSwitch.turnOnAgain()
        case .enableInputMethod: DoctorSession.perform(.enableInputMethod)
        case let .openPrivacy(pane): DoctorSession.perform(.openPrivacy(pane))
        case let .downloadPack(language): DoctorSession.perform(.downloadPack(language))
        case .openAppleIntelligenceSettings: DoctorSession.perform(.openAppleIntelligenceSettings)
        case .checkForUpdates: DoctorSession.perform(.checkForUpdates)
        case let .copyCommand(command):
            DoctorSession.perform(.copyCommand(command))
            copied = index
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                if self?.copied == index { self?.copied = nil }
            }
        }
        log.notice("assistant: a fix was done")
        lastProbe = nil
        Task { @MainActor [weak self] in
            await DoctorSession.settle(moment: 0.5)
            self?.reprobe()
        }
    }

    private func config() -> Config { (try? Config.load(from: AIConfigSession.url)) ?? .default }

    func reset() {
        cancelRequest()
        checkTask?.cancel()
        connectionTask?.cancel()
        (request, preview, lines, message, applied, appliedWritesSettings, undone, connection) = ("", nil, [], nil, nil, false, nil, nil)
        (findings, checking, question, questionNote, explanation, recommended, copied, showsFine) = (
            [], false, "", nil, nil, [], nil, false
        )
        (probes, connectionTests, lastProbe, tested, checkingConnection, pendingReprobe) = (0, 0, nil, nil, false, false)
    }
}

struct ChangeCard: View {
    @ObservedObject var assistant: AssistantModel

    var body: some View {
        if assistant.showsChange {
            Section {
                if !assistant.request.isEmpty {
                    Label(assistant.request, systemImage: "wand.and.stars").fixedSize(horizontal: false, vertical: true)
                }
                if assistant.working {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(tr("正在问 AI…", "Asking the AI…")).foregroundStyle(.secondary)
                        Spacer()
                        Button(tr("取消", "Cancel")) { assistant.cancelRequest() }
                            .keyboardShortcut(.cancelAction)
                    }
                }
                if let notice = assistant.notice {
                    Label(notice, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let preview = assistant.preview {
                    ForEach(Array(preview.rows.enumerated()), id: \.offset) { index, row in
                        previewRow(row, line: assistant.lines.indices.contains(index) ? assistant.lines[index] : "")
                    }
                    if preview.droppedKey {
                        Label(AssistantModel.droppedKeyNote, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.orange)
                    }
                    if let note = preview.note {
                        Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Spacer()
                        Button(tr("取消", "Cancel")) { assistant.dismissPreview() }
                            .keyboardShortcut(.cancelAction)
                        Button(tr("应用", "Apply")) { assistant.apply() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .buttonStyle(.borderedProminent)
                            .disabled(!preview.canApply)
                    }
                }
                if let message = assistant.message {
                    Label(message, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                }
                if let applied = assistant.applied {
                    HStack {
                        Label(applied, systemImage: "checkmark.circle.fill").labelStyle(StatusLabelStyle(color: .green))
                        Spacer()
                        if assistant.canUndo {
                            Button(tr("撤销", "Undo")) { assistant.undo() }
                        }
                    }
                    if let connection = assistant.connection {
                        Text(connection).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                if let undone = assistant.undone {
                    Label(undone, systemImage: "arrow.uturn.backward.circle").foregroundStyle(.secondary)
                }
                if !assistant.working, assistant.preview == nil {
                    HStack {
                        Spacer()
                        Button(tr("完成", "Done")) { assistant.dismissOutcome() }
                    }
                }
            } header: {
                SectionTitle(
                    tr("用一句话改设置", "Change settings in a sentence"), icon: CandidateView.Icon(symbol: "wand.and.stars", color: .systemPurple)
                )
            }
        }
    }

    @ViewBuilder private func previewRow(_ row: AIConfig.Row, line: String) -> some View {
        switch row.status {
        case .change:
            LabeledContent(row.label) {
                Text((row.old ?? "") + " → " + (row.new ?? "")).multilineTextAlignment(.trailing)
            }
        case .refused:
            Text(line).foregroundStyle(.secondary)
        case .needsKey:
            Label(line, systemImage: "key.fill").labelStyle(StatusLabelStyle(color: .orange))
        case .action:
            Text(line)
        }
    }
}

struct ProblemBanners: View {
    @ObservedObject var assistant: AssistantModel
    let page: SettingsPage

    var body: some View {
        let shown = assistant.issues.filter { SettingsPage.of($0.element.area) == page }
        if !shown.isEmpty {
            Section {
                ForEach(shown, id: \.offset) { index, finding in
                    FindingRow(assistant: assistant, finding: finding, index: index, brief: true)
                        .listRowBackground(TroubleshootSheet.color(finding.status).opacity(0.1))
                        .onAppear { assistant.appearedInALanguage() }
                }
            }
        }
    }
}

struct FindingRow: View {
    @ObservedObject var assistant: AssistantModel
    let finding: Doctor.Finding
    let index: Int
    var brief = false

    var body: some View {
        LabeledContent {
            if let fix = finding.fix {
                if assistant.copied == index {
                    Text(tr("已复制", "Copied")).foregroundStyle(.secondary)
                } else if assistant.recommended.contains(fix) {
                    Button(Self.title(fix)) { assistant.fix(index) }.buttonStyle(.borderedProminent)
                } else {
                    Button(Self.title(fix)) { assistant.fix(index) }
                }
            }
        } label: {
            TroubleshootSheet.statusTitled(finding.status, finding.title, brief ? finding.summary ?? finding.detail : finding.detail)
        }
    }

    static func title(_ fix: Doctor.Fix) -> String {
        switch fix {
        case .enableInputMethod: return tr("重新启用输入法", "Enable Input Method")
        case .openPrivacy, .openAppleIntelligenceSettings: return tr("打开系统设置", "Open System Settings")
        case .downloadPack: return tr("下载", "Download")
        case .repairConfig, .resaveConfig: return tr("查看修改…", "Review Changes…")
        case .openKeyField(.hosted): return tr("登录…", "Sign In…")
        case .openKeyField(.bedrock): return tr("查看 AWS profile…", "Check AWS Profile…")
        case .openKeyField: return tr("添加密钥…", "Add Key…")
        case .turnOnAutocomplete: return tr("打开", "Turn On")
        case .copyCommand: return tr("复制命令", "Copy Command")
        case .checkForUpdates: return tr("检查更新", "Check for Updates")
        }
    }
}

struct TroubleshootSummary: View {
    @ObservedObject var assistant: AssistantModel

    var body: some View {
        let issues = assistant.issues.map(\.element)
        if let worst = issues.map(\.status).min() {
            Label(
                issues.count == 1
                    ? tr("有 1 项要看一下", "1 thing to look at") : tr("有 \(issues.count) 项要看一下", "\(issues.count) things to look at"),
                systemImage: TroubleshootSheet.symbol(worst)
            )
            .labelStyle(StatusLabelStyle(color: TroubleshootSheet.color(worst))).font(.callout)
        } else if assistant.allFine {
            Label(tr("一切正常", "Everything looks good"), systemImage: TroubleshootSheet.symbol(.ok))
                .labelStyle(StatusLabelStyle(color: .green)).font(.callout)
        }
    }
}

struct TroubleshootSheet: View {
    @ObservedObject var assistant: AssistantModel
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ChangeCard(assistant: assistant)
                checkSection
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            HStack {
                Spacer()
                Button(tr("完成", "Done"), action: done).keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: 640, height: 560)
        .onAppear { assistant.probe() }
    }

    @ViewBuilder private var checkSection: some View {
        Section {
            LabeledContent(tr("问题", "Question")) {
                HStack(spacing: 8) {
                    TextField(text: $assistant.question, prompt: Text(tr("遇到什么问题？（可选）", "What's wrong? (optional)"))) {
                        Text(tr("问题", "Question"))
                    }
                    .labelsHidden()
                    .onSubmit { if !assistant.question.trimmingCharacters(in: .whitespaces).isEmpty { assistant.check() } }
                    Button(tr("检查", "Check")) { assistant.check() }
                        .disabled(assistant.checkingConnection)
                }
            }
            if let note = assistant.questionNote {
                Label(note, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
            }
            if let explanation = assistant.explanation {
                Label(explanation, systemImage: "sparkles").labelStyle(StatusLabelStyle(color: .purple))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(assistant.issues, id: \.offset) { index, finding in
                FindingRow(assistant: assistant, finding: finding, index: index)
            }
            if let fold = assistant.fold {
                DisclosureGroup(isExpanded: $assistant.showsFine) {
                    ForEach(assistant.fine, id: \.offset) { index, finding in
                        FindingRow(assistant: assistant, finding: finding, index: index)
                    }
                } label: {
                    Self.statusTitled(.ok, fold, nil)
                }
                .disclosureGroupStyle(RowDisclosureStyle())
            }
        } header: {
            HStack(spacing: 8) {
                SectionTitle(SettingsSpot.troubleshoot.title, icon: SettingsPage.about.icon)
                if assistant.checking {
                    ProgressView().controlSize(.small).padding(.top, 6)
                }
            }
        }
    }

    static func statusTitled(_ status: Doctor.Status, _ title: String, _ note: String?) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let note {
                    Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        } icon: {
            Image(systemName: Self.symbol(status)).accessibilityLabel(status.mark)
        }
        .labelStyle(StatusLabelStyle(color: Self.color(status)))
    }

    static func symbol(_ status: Doctor.Status) -> String {
        switch status {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .problem: return "xmark.circle.fill"
        }
    }

    static func color(_ status: Doctor.Status) -> Color {
        switch status {
        case .ok: return .green
        case .warning: return .orange
        case .problem: return .red
        }
    }
}

private struct StatusLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline) {
            configuration.icon.foregroundStyle(color).frame(width: 20)
            configuration.title
        }
    }
}
