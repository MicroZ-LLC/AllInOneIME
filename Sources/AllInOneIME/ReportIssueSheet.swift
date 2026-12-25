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
    @Published var words = ""
    private var task: Task<Void, Never>?
    private var sending: Task<Void, Never>?
    var deliver: ReportDelivery.Send = { try await ReportDelivery.send($0) }

    enum Delivery {
        case ready
        case sending
        case failed
        case sent
    }

    func start(config: Config, frontApp app: String? = Bundle.main.bundleIdentifier) {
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
        guard delivery == .ready || delivery == .failed, let outgoing else { return false }
        return !isWriting || !outgoing.sentence.isEmpty
    }

    func send() {
        guard canSend, let message = outgoing?.message else { return }
        stopWriting()
        delivery = .sending
        sending = Task { @MainActor [weak self, deliver] in
            var sent = true
            do { try await deliver(message) } catch { sent = false }
            guard !Task.isCancelled else { return }
            log.notice("@reportissue (Settings): \(sent ? "sent" : "not sent", privacy: .public)")
            self?.delivery = sent ? .sent : .failed
        }
    }

    func copy() {
        guard let report = outgoing else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report.title + "\n\n" + report.message.body, forType: .string)
    }

    func open() {
        guard let report = outgoing else { return }
        ReportPictures.copyOwnWindow(SettingsWindow.shared.window?.contentView)
        NSWorkspace.shared.openWithoutWaiting(report.url)
        cancel()
    }

    func cancel() {
        stopWriting()
        sending?.cancel()
        (sending, report, delivery, words) = (nil, nil, .ready, "")
    }

    private func stopWriting() {
        task?.cancel()
        (task, writing) = (nil, nil)
    }

    var isWriting: Bool { writing != nil }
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
                    .disabled(draft.delivery == .sending)
                content
                Divider()
                Text(tr("按「发送」只发给我们，不公开，不带截图。在那之前不会发给我们。",
                        "Send sends this only to us, not in public, with no screenshot. Nothing is sent to us before that.")).font(.callout)
                if draft.delivery == .failed {
                    Text(tr("没有发出去。检查网络后再试，或复制报告用别的方式发给我们。",
                            "It wasn't sent. Check the network and try again, or copy the report and send it another way."))
                        .font(.callout).foregroundStyle(.red)
                }
                buttons
            }
        }
        .padding(20)
        .frame(width: 520)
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
            Text(report.title.isEmpty ? tr("（没有写说明）", "(nothing written)") : report.title).font(.headline).lineLimit(3)
            lines(report.written.map { IssueDraft.firstLines(of: $0) } ?? [])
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
            if draft.delivery == .failed {
                Button(tr("复制报告", "Copy the Report")) { draft.copy() }
            }
            Spacer()
            if draft.delivery == .sending { ProgressView().controlSize(.small) }
            Button(tr("取消", "Cancel")) { draft.cancel() }.keyboardShortcut(.cancelAction)
            Button(tr("发送", "Send")) { draft.send() }.keyboardShortcut(.defaultAction).disabled(!draft.canSend)
        }
    }

    private func lines(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}
