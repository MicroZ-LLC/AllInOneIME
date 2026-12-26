import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct ReportIssueButton: View {
    let config: Config
    @ObservedObject private var draft = SettingsReportDraft.shared

    var body: some View {
        Button(tr("报告问题…", "Report an Issue…")) { draft.start(config: config) }
            .sheet(isPresented: Binding(get: { draft.report != nil }, set: { if !$0 { draft.cancel() } })) {
                ReportIssueSheet(draft: draft)
            }
    }
}

@MainActor
final class SettingsReportDraft: ObservableObject {
    static let shared = OffMainPublishLog.watched(SettingsReportDraft())

    @Published private(set) var report: IssueReport?
    @Published private(set) var writing: String?
    @Published private(set) var delivery = Delivery.ready
    @Published private(set) var heldBySecureInput = false
    @Published var words = ""
    private var task: Task<Void, Never>?
    private var sending: Task<Void, Never>?
    private var openings = 0
    var deliver: ReportDelivery.Send = { try await ReportDelivery.send($0) }
    var openPage: @MainActor (URL, _ finished: @escaping @MainActor @Sendable (_ opened: Bool) -> Void) -> Void = { url, finished in
        NSWorkspace.shared.openWithoutWaiting(url, failed: { finished(false) }, opened: { finished(true) })
    }

    enum Delivery {
        case ready
        case sending
        case failed
        case tooManyToday
        case opening
        case notOpened
        case sent
    }

    func start(config: Config, frontApp app: String? = Bundle.main.bundleIdentifier) {
        guard !holdsUnsentReport else { return }
        cancel()
        let now = ProcessInfo.processInfo.systemUptime
        let context = IssueDraft.Context(trace: ReportTraceRecorder.shared.trace.lines(at: now), frontApp: app,
                                         problems: RecentProblems.shared.withLock { $0.lines(now: Date()) })
        let template = IssueDraft.template(sentence: "", context: context, diagnostics: IssueReporting.current(config: config))
        report = template
        guard !SecureInput.isOn, config.allowsAI(in: app) else { return }
        writing = ""
        let stream = sharedConverter.generate(.reportIssue, input: IssueDraft.prompt(for: template), app: app)
        task = Task { @MainActor [weak self] in
            let deadline = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(IssueDraft.timeout))
                if !Task.isCancelled { self?.giveUp() }
            }
            defer { deadline.cancel() }
            var text = ""
            do {
                for try await update in stream where !Task.isCancelled {
                    text = update.result.versions.first?.text ?? text
                    self?.writing = text
                }
            } catch {
                log.notice("@reportissue (Settings): the AI's draft failed, the template instead")
            }
            guard !Task.isCancelled, let self else { return }
            if let written = IssueDraft.written(text, onto: template) { report = written }
            writing = nil
        }
    }

    private func giveUp() {
        stopWriting()
        log.notice("@reportissue (Settings): the AI's draft took too long, the template instead")
    }

    var outgoing: IssueReport? {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let report, !words.isEmpty else { return report }
        return IssueReport(title: words, sentence: words, diagnostics: report.diagnostics, facts: report.facts, trace: report.trace)
    }

    var canSend: Bool {
        guard !isLeaving, delivery != .sent, let outgoing else { return false }
        return !isWriting || !outgoing.sentence.isEmpty
    }

    func send() {
        guard canSend, mayLeave(), let message = outgoing?.message else { return }
        stopWriting()
        delivery = .sending
        sending = Task { @MainActor [weak self, deliver] in
            let outcome = await ReportDelivery.outcome(of: message, with: deliver)
            guard !Task.isCancelled else { return }
            log.notice("@reportissue (Settings): \(String(describing: outcome), privacy: .public)")
            self?.delivery = switch outcome {
            case .sent: .sent
            case .notSent: .failed
            case .tooManyToday: .tooManyToday
            }
        }
    }

    private func mayLeave() -> Bool {
        heldBySecureInput = SecureInput.isOn
        return !heldBySecureInput
    }

    func copy() {
        guard mayLeave(), let report = outgoing else { return }
        ReportPictures.pasteboard.clearContents()
        ReportPictures.pasteboard.setString(report.title + "\n\n" + report.message.body, forType: .string)
    }

    func open() {
        guard canSend, mayLeave(), let report = outgoing else { return }
        stopWriting()
        delivery = .opening
        openings += 1
        let opening = openings
        ReportPictures.copyOwnWindow(SettingsWindow.shared.window?.contentView)
        openPage(report.url) { [weak self] opened in
            guard let self, delivery == .opening, opening == openings else { return }
            if opened { cancel() } else { delivery = .notOpened }
        }
    }

    func cancel() {
        stopWriting()
        sending?.cancel()
        (sending, report, delivery, words, heldBySecureInput) = (nil, nil, .ready, "", false)
    }

    private func stopWriting() {
        task?.cancel()
        (task, writing) = (nil, nil)
    }

    private var holdsUnsentReport: Bool {
        report != nil && delivery != .sent && (delivery != .ready || !words.isEmpty)
    }

    var isWriting: Bool { writing != nil }
    var isLeaving: Bool { delivery == .sending || delivery == .opening }
    var hasFailed: Bool { delivery == .failed || delivery == .tooManyToday || delivery == .notOpened }
}

struct ReportIssueSheet: View {
    @ObservedObject var draft: SettingsReportDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if draft.delivery == .sent {
                sent
            } else {
                TextField(tr("哪里不对？写一两句，什么语言都行（可不填）", "What went wrong? A sentence or two, in any language (optional)"),
                          text: $draft.words, axis: .vertical)
                    .lineLimit(2...5)
                    .disabled(draft.isLeaving)
                ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 240)
                Divider()
                Text(tr("按「发送」只发给我们，不公开，不带截图。在那之前报告不会发给我们；如果由你选的 AI 写草稿，它会先拿到这些信息。",
                        "Send sends this only to us, not in public, with no screenshot. The report isn't sent to us before that; if the AI you chose drafts it, it gets these facts first.")).font(.callout)
                if let problem {
                    Text(problem).font(.callout).foregroundStyle(.red)
                }
                buttons
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private var problem: String? {
        if draft.heldBySecureInput {
            return tr("正在输入密码，现在什么都不会发出去。输完再试。", "A password is being typed, so nothing is sent now. Try again after that.")
        }
        switch draft.delivery {
        case .failed:
            return tr("没有发出去。检查网络后再试，或复制报告用别的方式发给我们。",
                      "It wasn't sent. Check the network and try again, or copy the report and send it another way.")
        case .tooManyToday:
            return tr("没有发出去：今天收到的报告太多了。请明天再发，或复制报告用别的方式发给我们。",
                      "It wasn't sent: too many reports today. Send it tomorrow, or copy the report and send it another way.")
        case .notOpened:
            return tr("没有打开 GitHub 页面。再试一次，或复制报告用别的方式发给我们。",
                      "The GitHub page didn't open. Try again, or copy the report and send it another way.")
        default:
            return nil
        }
    }

    @ViewBuilder private var content: some View {
        if let writing = draft.writing, draft.outgoing?.sentence.isEmpty == true {
            let preview = IssueDraft.preview(writing)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(tr("AI 在写问题报告…", "The AI is writing the report…")).foregroundStyle(.secondary)
            }
            Text(preview.title.isEmpty ? tr("正在写标题…", "Writing the title…") : preview.title).font(.headline)
            lines(preview.lines)
        } else if let report = draft.outgoing {
            Text(report.title.isEmpty ? tr("（没有写说明）", "(nothing written)") : report.title).font(.headline)
            lines(report.written.map { IssueDraft.firstLines(of: $0, limit: .max) } ?? [])
            Text(tr("会一起发送：", "Sent along:")).font(.callout)
            lines(report.filledIn(InterfaceWords(language: UIText.language)))
        }
    }

    private var sent: some View {
        HStack {
            Label(tr("已发送，谢谢你的反馈", "Sent. Thank you for the report"), systemImage: "checkmark.circle.fill")
            Spacer()
            Button(tr("完成", "Done")) { draft.cancel() }.keyboardShortcut(.defaultAction)
        }
    }

    private var buttons: some View {
        HStack {
            Button(tr("在 GitHub 上公开提交…", "Post It Publicly on GitHub…")) { draft.open() }
                .disabled(!draft.canSend)
                .help(tr("要有 GitHub 账号。截图会复制到剪贴板，在 GitHub 页面上按 ⌘V 贴上。",
                         "Needs a GitHub account. A screenshot goes on the clipboard: press ⌘V on the GitHub page."))
            if draft.hasFailed {
                Button(tr("复制报告", "Copy the Report")) { draft.copy() }
            }
            Spacer()
            if draft.isLeaving { ProgressView().controlSize(.small) }
            Button(tr("取消", "Cancel")) { draft.cancel() }.keyboardShortcut(.cancelAction)
            Button(tr("发送", "Send")) { draft.send() }.keyboardShortcut(.defaultAction).disabled(!draft.canSend)
        }
    }

    private func lines(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
