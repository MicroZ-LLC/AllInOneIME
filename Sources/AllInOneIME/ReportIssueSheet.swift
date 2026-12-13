import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

/// Settings → About's "Report an Issue…" (0.7.8), and the input menu's where no text field is being typed in
/// (`reportIssue`): `@reportissue`'s flow with nothing written, where no text field has the focus (no panel at a caret):
/// the same draft (`IssueDraft`: the trace, the input scheme, the app it was started in (Settings': this one; the menu's:
/// the app in front), the recent problems, the diagnostics; the AI's where AI may run in that app, else the template,
/// within `IssueDraft.timeout`), shown in a sheet; Open on GitHub puts a picture of this window on the clipboard (our
/// own: no permission) and opens the new-issue page, where the user submits it. Cancel opens nothing.
struct ReportIssueButton: View {
    let config: Config
    /// The one the input menu starts too, where no text field is being typed in (`reportIssue`).
    @ObservedObject private var draft = SettingsReportDraft.shared

    var body: some View {
        Button(tr("报告问题…", "Report an Issue…")) { draft.start(config: config) }
            .sheet(isPresented: Binding(get: { draft.report != nil }, set: { if !$0 { draft.cancel() } })) {
                ReportIssueSheet(draft: draft)
            }
    }
}

/// The draft being written or shown (`ReportIssueButton`).
@MainActor
final class SettingsReportDraft: ObservableObject {
    static let shared = SettingsReportDraft()

    /// The issue as it is now: the template, then the AI's draft as it comes; nil: none started.
    @Published private(set) var report: IssueReport?
    /// The AI's draft so far, while it's written (nil: not writing).
    @Published private(set) var writing: String?
    private var task: Task<Void, Never>?

    /// `app`: the one the report was started in, its No AI the AI's gate (the input menu's: the app in front).
    func start(config: Config, frontApp app: String? = Bundle.main.bundleIdentifier) {
        cancel()
        let now = ProcessInfo.processInfo.systemUptime
        let context = IssueDraft.Context(trace: ReportTraceRecorder.shared.trace.lines(at: now), frontApp: app,
                                         problems: RecentProblems.shared.withLock { $0.lines(now: Date()) })
        let template = IssueDraft.template(sentence: "", context: context, diagnostics: IssueReporting.current(config: config))
        report = template
        // The AI only where it may run in that app (its No AI), through the user's own provider, as any AI command; never
        // while secure input is on (nothing is sent to a model then: SecureInput), the template then, as in the panel.
        guard !SecureInput.isOn, config.allowsAI(in: app) else { return }
        writing = ""
        let stream = sharedConverter.generate(.reportIssue, input: IssueDraft.prompt(for: template), app: app)
        task = Task { @MainActor [weak self] in
            // Past its time the template stays (`giveUp`).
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

    /// The AI's draft took too long: given up, the template stays.
    private func giveUp() {
        task?.cancel()
        (task, writing) = (nil, nil)
        log.notice("@reportissue (Settings): the AI's draft took too long, the template instead")
    }

    /// The page opened in the browser, a picture of the Settings window on the clipboard first.
    func open() {
        guard let report else { return }
        if let view = SettingsWindow.shared.window?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                ClipboardHistoryShared.tick()  // what was on the clipboard, into clipboard history first
                _ = WeekStatsShareImage.put(png)
            }
        }
        NSWorkspace.shared.open(report.url)
        cancel()
    }

    /// Nothing opened; the draft goes.
    func cancel() {
        task?.cancel()
        (task, writing, report) = (nil, nil, nil)
    }

    /// The AI is writing the draft: it can't be opened yet.
    var isWriting: Bool { writing != nil }
}

/// The draft to confirm: its title and first lines, what goes with it, that nothing is sent before Submit on GitHub, and
/// the screenshot.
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
                lines(report.filledIn(InterfaceWords(language: UIText.language)))  // as the panel lists it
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
