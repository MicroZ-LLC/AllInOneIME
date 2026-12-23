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
    private var task: Task<Void, Never>?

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
        task?.cancel()
        (task, writing) = (nil, nil)
        log.notice("@reportissue (Settings): the AI's draft took too long, the template instead")
    }

    func open() {
        guard let report else { return }
        ReportPictures.copyOwnWindow(SettingsWindow.shared.window?.contentView)
        NSWorkspace.shared.openWithoutWaiting(report.url)
        cancel()
    }

    func cancel() {
        task?.cancel()
        (task, writing, report) = (nil, nil, nil)
    }

    var isWriting: Bool { writing != nil }
}

struct ReportIssueSheet: View {
    @ObservedObject var draft: SettingsReportDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let writing = draft.writing {
                let preview = IssueDraft.preview(writing)
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("AI 在写问题报告…", "The AI is writing the report…")).foregroundStyle(.secondary)
                }
                Text(preview.title.isEmpty ? tr("正在写标题…", "Writing the title…") : preview.title).font(.headline)
                lines(preview.lines)
            } else if let report = draft.report {
                Text(report.title.isEmpty ? tr("（标题在 GitHub 上写）", "(write the title on GitHub)") : report.title).font(.headline)
                lines(report.written.map { IssueDraft.firstLines(of: $0) } ?? [])
                Text(tr("会一起填进去：", "Also filled in:")).font(.callout)
                lines(report.filledIn(InterfaceWords(language: UIText.language)))
            }
            Divider()
            Text(tr("在 GitHub 上点「Submit」之前，什么都不会发送", "Nothing is sent until you click Submit on GitHub")).font(.callout)
            Text(tr("截图已复制：在 GitHub 页面上按 ⌘V（会替换剪贴板）", "Screenshot copied: press ⌘V on the GitHub page (it replaces the clipboard)"))
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(tr("取消", "Cancel")) { draft.cancel() }.keyboardShortcut(.cancelAction)
                Button(tr("在 GitHub 打开", "Open on GitHub")) { draft.open() }.keyboardShortcut(.defaultAction).disabled(draft.isWriting)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private func lines(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}
