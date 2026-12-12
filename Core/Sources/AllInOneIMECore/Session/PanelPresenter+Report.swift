import Foundation

/// `@reportissue`'s panel (0.7.8): the draft as the AI writes it (its title and first lines, streaming like any answer),
/// then the issue to confirm with what goes with it; that nothing is sent until the user clicks Submit on GitHub; and, on
/// the last line, the screenshot ⏎ puts on the clipboard (`ReportScreenshot`).
extension PanelPresenter {
    /// The issue's row: its title (none: written on GitHub), the first lines of the AI's draft under it. ⏎ opens it (its
    /// label); not while it is still written.
    func reportRow(_ choice: Composer.Choice, _ composer: Composer) -> PanelModel.Row {
        let lines: [String]
        if case .translating = composer.phase {
            lines = IssueDraft.preview(composer.result.versions.first?.text ?? "").lines
        } else {
            lines = composer.pendingIssue?.written.map { IssueDraft.firstLines(of: $0) } ?? []
        }
        let text = !choice.text.isEmpty ? choice.text
            : choice.isComplete ? t.tr("（标题在 GitHub 上写）", "(write the title on GitHub)") : t.tr("正在写标题…", "Writing the title…")
        return PanelModel.Row(label: terms.enter, text: text, comment: t.tr("在 GitHub 上新建问题", "new issue on GitHub"),
                              kind: .translation, isComplete: choice.isComplete, icon: composer.activeCommand.map(IconToken.command),
                              secondLine: lines.isEmpty ? nil : lines.joined(separator: " · "))
    }

    /// The status and the footer: while the AI writes, who writes it (Esc goes back); then what goes with it, and the
    /// keys. Either way the one line that nothing is sent before Submit on GitHub, and the screenshot's last.
    func reportPanel(_ model: inout PanelModel, _ composer: Composer) {
        let enter = terms.enter, nothingSent = t.tr("在 GitHub 上点「Submit」之前，什么都不会发送", "Nothing is sent until you click Submit on GitHub")
        let screenshot = reportScreenshotLine(composer.report.screenshot(!composer.draft.isEmpty))
        let back = PanelModel.Hint("Esc", t.tr("返回", "back"))
        if case .translating = composer.phase {
            model.status = .loading(t.tr("\(modelName) 在写问题报告…", "\(modelName) is writing the report…"))
            model.note = nothingSent
            model.hints = [back]
            model.footer = t.tr("写好后 \(enter) 在浏览器打开 · Esc 返回", "\(enter) opens it in the browser once written · Esc back")
            return
        }
        if let issue = composer.pendingIssue {
            let trace = issue.trace.isEmpty ? [] : [t.tr("事件记录：\(issue.trace.count) 条（只有种类，没有文字）",
                                                        "Event trace: \(issue.trace.count) lines (kinds only, no text)")]
            model.status = .list(t.tr("在 GitHub 上点「Submit」之前，什么都不会发送。会一起填进去：",
                                      "Nothing is sent until you click Submit on GitHub. Also filled in:"), items: issue.lines + issue.facts + trace)
        }
        model.note = screenshot
        model.hints = [PanelModel.Hint(enter, t.tr("在 GitHub 打开", "open on GitHub")), back]
        model.footer = t.tr("\(enter) 在浏览器打开，在 GitHub 上点提交 · Esc 返回", "\(enter) open in the browser, submit it on GitHub · Esc back")
            + (screenshot.map { " · " + $0 } ?? "")
    }

    /// What the panel's last line says of the screenshot; nil: the shell takes none.
    func reportScreenshotLine(_ screenshot: ReportScreenshot) -> String? {
        let paste = terms.command("V")
        switch screenshot {
        case .panel, .window:
            return t.tr("截图已复制：在 GitHub 页面上按 \(paste)（会替换剪贴板）", "Screenshot copied: press \(paste) on the GitHub page (it replaces the clipboard)")
        case .notAllowed:
            return t.tr("没有截图：没有屏幕录制权限", "No screenshot: screen recording isn't allowed")
        case .none:
            return nil
        }
    }
}
