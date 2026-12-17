import AllInOneIMECore
import AllInOneIMEMac
import AppKit

/// Clipboard history's text preview in the self-test (`--selftest DIR --clipboard-only`, after ClipboardHistorySelfTest's
/// part): ⌃V in a field of its own over a made-up history, the real panel, ↓ to a row; beside it the text of the row
/// chosen, where `TextPreviewLayout.frame` puts it (the checks the image's preview has: on the panel's right 8 pt from it,
/// on its left only without room there, its top at the row's unless moved onto the screen, never over the panel), as
/// much as fits in 12 lines, the line under it saying what didn't; none for a short text its row shows whole; gone once
/// Esc hides the panel. Each scene drawn offscreen, light and dark, next to the other snapshots
/// (`clipboard-text-preview-*.png`), the interface in Chinese for them. Nothing of the user's: not their clipboard, their
/// history or their texts (all made up here), and no text in the output but the rows' first lines the panel shows.
extension SelfTest {
    /// A scene: the history (newest first, each copied `ago` seconds before), how many ↓ from the first row, and where
    /// the caret is (nil: the fake field's own).
    struct TextPreviewScene {
        var name: String
        var history: [(text: String, ago: TimeInterval)]
        var downs = 0
        var caret: NSRect?
    }

    /// What a scene showed: the panel and the row chosen (its top), the screen's visible frame, the preview's row, frame
    /// and drawing (nil: none), whether its window was over the panel, and whether it went once Esc hid the panel.
    struct TextPreviewSeen {
        var panel = NSRect.zero
        var rowTop: CGFloat = 0
        var visible = NSRect.zero
        var row: Int?
        var frame: NSRect?
        var drawn: TextShown?
        var overPanel = false
        var pointerOnPanel = false
        var gone = false
    }

    /// Made-up texts: a notice of several paragraphs (as the owner's mockup's first scene), a piece of code longer than 12
    /// lines, and short ones a row shows whole.
    enum TextPreviewSamples {
        static let notice = """
            各位好，

            本周五的产品分享会改到下午两点半，地点换到 5 楼的小会议室（靠窗那间）。

            请大家在周四下班前把材料放进共享文件夹：
            1. 这两周做完的事
            2. 卡住的地方和需要的帮助
            3. 接下来两周的打算

            有问题随时找我，谢谢。
            """
        static let code = """
            func greet(_ name: String) -> String {
                let clean = name.trimmed()
                guard !clean.isEmpty else {
                    return "Hello!"
                }
                return "Hello, \\(clean)!"
            }

            struct Counter {
                private(set) var value = 0

                mutating func step(by n: Int = 1) {
                    value += n
                }

                mutating func reset() { value = 0 }
            }
            """
        static let link = "https://example.com/zh-cn/notes/"
        static let command = "git worktree add ~/work/demo-branch"
        static let thanks = "谢谢！"
    }

    static func testClipboardTextPreview(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("Clipboard history: a text's preview beside the panel (the row chosen; none for a short one; gone with the panel)",
                needs: .composing)
        let saved = (history: controller.services.clipboardHistory, read: controller.readClipboard, peek: controller.peekClipboard)
        let (savedOverride, savedLanguage) = (controller.clientOverride, settings.uiLanguage)
        defer {
            controller.services.clipboardHistory = saved.history
            (controller.readClipboard, controller.peekClipboard) = (saved.read, saved.peek)
            (controller.clientOverride, settings.uiLanguage) = (savedOverride, savedLanguage)
            controller.applySettings()
            controller.activateServer(client)
            controller.composer.setInputMode(settings.defaultInput)
        }
        settings.uiLanguage = "zh"  // the snapshots in Chinese, as the mockup
        controller.applySettings()
        typealias S = TextPreviewSamples
        let day: TimeInterval = 86_400
        let notice = TextPreviewScene(name: "clipboard-text-preview-notice",
                                      history: [(S.link, 120), (S.notice, 600), (S.command, 3_600), (S.thanks, day)], downs: 1)
        let seen = showTextPreview(controller, notice, in: snapshotDirectory)
        checkTextPreview(seen, of: S.notice, row: 1, footer: ClipboardTextPreview.footer(lines: 10, hidden: 0, characters: S.notice.count,
                                                                                          cut: false, language: UIText.language),
                         "a notice of 10 lines chosen (↓)")

        let code = TextPreviewScene(name: "clipboard-text-preview-code", history: [(S.code, 5), (S.notice, 600), (S.thanks, day)])
        checkTextPreview(showTextPreview(controller, code, in: snapshotDirectory), of: S.code, row: 0,
                         footer: ClipboardTextPreview.footer(lines: 17, hidden: 5, characters: S.code.count, cut: true, language: UIText.language),
                         "17 lines of code, the first row")

        testShortTextHasNoPreview(controller, in: snapshotDirectory)

        // The panel at the screen's right edge: the preview on its left.
        let visible = (CandidatePanel.shared.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        var edge = notice
        (edge.name, edge.caret) = ("clipboard-text-preview-left", NSRect(x: visible.maxX - 120, y: visible.midY + 120, width: 1, height: 18))
        let left = showTextPreview(controller, edge, in: snapshotDirectory)
        checkTextPreview(left, of: S.notice, row: 1, footer: nil, "the panel at the screen's right edge")
        check(left.frame.map { $0.maxX == left.panel.minX - ImagePreviewLayout.gap } == true,
              "the panel at the screen's right edge (\(NSStringFromRect(left.panel)) on \(NSStringFromRect(left.visible))): the preview "
              + "on its left (\(left.frame.map(NSStringFromRect) ?? "none"))")
    }

    /// A short text first: no preview for it, nor for a one-line link the row shows whole; ↓ to a notice brings one, the
    /// preview following the row chosen.
    static func testShortTextHasNoPreview(_ controller: AllInOneIMEInputController, in directory: URL) {
        typealias S = TextPreviewSamples
        let short = TextPreviewScene(name: "clipboard-text-preview-short", history: [(S.thanks, 30), (S.link, 120), (S.notice, 600)])
        let shown = showTextPreview(controller, short, in: directory) { field in
            // ↓ to the link (one line, shown whole), then to the notice.
            let preview = ImagePreview.shared
            _ = controller.handle(event("", code: VirtualKey.down), client: field)
            _ = pump(timeout: 0.5) { false }
            let onLink = preview.textShown == nil && preview.shown == nil
            _ = controller.handle(event("", code: VirtualKey.down), client: field)
            let onNotice = pump(timeout: 2) { preview.textShown?.row == 2 }
            return onLink && onNotice
        }
        check(shown.seen.row == nil && shown.seen.frame == nil && shown.seen.gone && shown.followed,
              "clipboard history, a short text chosen (\(S.thanks.count) characters, its row shows it whole): no preview; none on ↓ to "
              + "a link shown whole either; ↓ again to a notice: its preview (\(shown.followed)); \(shown.seen.gone ? "gone" : "still shown") "
              + "once Esc hid the panel")
    }

    /// `scene` shown: ⌃V in a field of its own, `downs` ↓, the preview waited for (a turn of the run loop after the key);
    /// snapshots of the panel and the preview (or the panel alone), light and dark; then Esc, and whether the preview
    /// went with the panel.
    static func showTextPreview(_ controller: AllInOneIMEInputController, _ scene: TextPreviewScene, in directory: URL) -> TextPreviewSeen {
        showTextPreview(controller, scene, in: directory) { _ in true }.seen
    }

    /// The same, `then` run on the field before Esc (its answer handed back as `followed`).
    static func showTextPreview(_ controller: AllInOneIMEInputController, _ scene: TextPreviewScene, in directory: URL,
                                then: (FakeTextClient) -> Bool) -> (seen: TextPreviewSeen, followed: Bool) {
        let panel = CandidatePanel.shared, preview = ImagePreview.shared
        let now = Date()
        let items = scene.history.map { ClipboardHistoryItem(text: $0.text, copiedAt: now - $0.ago) }
        controller.services.clipboardHistory = ClipboardHistoryServices(state: { .recording }, items: { items }, canPassPasteKey: { false },
                                                                       firstShowing: { false }, now: { now })
        let newest = items.first?.text ?? ""
        (controller.peekClipboard, controller.readClipboard) = ({ .text(newest) }, { .text(newest) })
        let field = FakeTextClient()
        if let caret = scene.caret { field.caretRect = caret }
        controller.activateServer(field)
        controller.composer.setInputMode(.english)
        controller.clientOverride = field
        _ = controller.handle(controlV, client: field)
        _ = pump(timeout: 3) { panel.isShowing && panel.view.model.rows.count == items.count }
        for _ in 0..<scene.downs { _ = controller.handle(event("", code: VirtualKey.down), client: field) }
        let chosen = scene.downs
        _ = pump(timeout: 2) { preview.textShown?.row == chosen }
        _ = pump(timeout: 0.3) { false }  // and nothing else after it
        var seen = TextPreviewSeen()
        seen.panel = panel.frame
        seen.visible = (panel.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        seen.rowTop = preview.rowFrame(chosen, in: panel)?.maxY ?? 0
        (seen.row, seen.frame, seen.drawn) = (preview.textShown?.row, preview.textShown?.frame, preview.view.text)
        seen.overPanel = panel.overlapping.contains { $0 === preview.window }
        seen.pointerOnPanel = panel.frame.contains(NSEvent.mouseLocation)
        for (appearance, dark) in [(NSAppearance.Name.aqua, ""), (.darkAqua, "-dark")] {
            writeTextPreviewSnapshot(scene.name + dark, in: directory, appearance: appearance)
        }
        let followed = then(field)
        _ = escape(controller, field)
        _ = pump(timeout: 0.5) { preview.textShown == nil && !preview.window.isVisible }
        seen.gone = !panel.isShowing && preview.textShown == nil && preview.shown == nil && !preview.window.isVisible
        controller.deactivateServer(field)
        return (seen, followed)
    }

    /// The panel and the preview beside it as `ImagePreview.snapshot` draws them (the panel alone without a preview).
    static func writeTextPreviewSnapshot(_ name: String, in directory: URL, appearance: NSAppearance.Name) {
        guard let rep = ImagePreview.shared.snapshot(appearance: appearance) else {
            return snapshot(name, in: directory, appearance: appearance)
        }
        let url = directory.appendingPathComponent("\(name).png")
        if let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: url)) != nil { print("  snapshot \(url.path)") }
    }

    /// The preview of `text` shown for `row`, as `TextPreviewLayout.frame` places it beside the panel and as much of it as
    /// fits, `footer` under it (nil: not checked), gone with the panel.
    static func checkTextPreview(_ seen: TextPreviewSeen, of text: String, row: Int, footer: String?, _ what: String) {
        let placed = TextPreviewLayout.frame(panel: seen.panel, rowTop: seen.rowTop, visible: seen.visible) {
            ImagePreview.preview(of: text, width: $0).size
        }
        let roomRight = (seen.visible.maxX - seen.panel.maxX - ImagePreviewLayout.gap).rounded(.down)
        let rules = seen.frame.map { frame in
            let side = roomRight >= TextPreviewLayout.minWidth
                ? frame.minX == seen.panel.maxX + ImagePreviewLayout.gap : frame.maxX == seen.panel.minX - ImagePreviewLayout.gap
            let top = abs(frame.maxY - seen.rowTop) < 0.5 || frame.minY == seen.visible.minY || frame.maxY == seen.visible.maxY
            return frame == placed && side && top && !frame.intersects(seen.panel) && seen.visible.contains(frame) && !seen.overPanel
                && frame.width <= TextPreviewLayout.maxWidth && frame.width >= TextPreviewLayout.minWidth
        } ?? false
        let body = ClipboardTextPreview.body(text)
        let drawn = seen.drawn.map { body.hasPrefix($0.fitted.text) && $0.fitted.lines <= TextPreviewLayout.maxLines
            && (footer == nil || $0.footer == footer) } ?? false
        check((seen.row == row || seen.pointerOnPanel) && rules && drawn && seen.gone,
              "clipboard history, \(what): row \(row + 1)'s text beside the panel (shown for row \(seen.row.map { "\($0 + 1)" } ?? "none")"
              + "\(seen.pointerOnPanel ? ", the pointer on the panel" : "")) at \(seen.frame.map(NSStringFromRect) ?? "none") by the panel's "
              + "\(NSStringFromRect(seen.panel)), the row's top \(seen.rowTop), \(seen.drawn.map { "\($0.fitted.lines) lines drawn" } ?? "nothing drawn")"
              + ", \"\(seen.drawn?.footer ?? "")\"\(seen.overPanel ? ", over the panel" : ""); \(seen.gone ? "gone" : "still shown") once Esc hid the panel")
    }
}
