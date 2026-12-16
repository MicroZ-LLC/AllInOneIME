#if canImport(AppKit)
import AppKit

/// The candidate panel for VoiceOver (the input method's `CandidateView`, which draws every row itself): a list, named,
/// with an element for each row shown ("1 你好", the highlighted one selected), the status and the footer; and what
/// changes said aloud: the highlighted row as ↑↓ move it or results stream in, once a burst of changes settles
/// (`delay`), not at each.
/// A panel's view that draws a button of its own (a conversation's: `PanelModel.Chat.continueButton`): where it is, and
/// what a press does; nil while there is none. `PanelAccessibility` gives VoiceOver a button for it.
@MainActor
public protocol PanelAccessibilityButton: AnyObject {
    var accessibilityButton: (frame: NSRect, press: @MainActor @Sendable () -> Void)? { get }
}

@MainActor
public final class PanelAccessibility {
    /// How long the model stays as it is before what changed is said.
    public static let delay: TimeInterval = 0.2

    private weak var view: NSView?
    private var elements: [NSAccessibilityElement]?
    /// Where the elements were made for (the rows' frames, the status's, the footer's, the view's bounds): laid out again
    /// (scrolled, wider, on the other side of the caret), they are made again.
    private var madeFor: [NSRect] = []
    private var pending: DispatchWorkItem?

    public init(view: NSView) {
        self.view = view
    }

    /// The list's name.
    public static var listLabel: String { tr("候选", "Candidates") }

    /// A row as said: its number (a key), in a conversation the round it starts ("第 2 轮") and who says it ("你", "AI",
    /// for the prefix of its text: `PanelModel.Row.said`), its text and its comment.
    public static func label(_ row: PanelModel.Row) -> String {
        let who: String
        switch row.chatLine {
        case let .question(badge, _, _)?, let .answer(badge, _)?: who = badge
        case .version?, nil: who = ""
        }
        return [row.label, row.roundName ?? "", who, row.said, row.comment].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The model changed: the elements are made again when next asked for, and what it shows now said once the changes
    /// settle (`say`), where the highlighted row (or the status) is another than before.
    public func changed(from old: PanelModel, to model: PanelModel, say: @escaping (String) -> Void) {
        elements = nil
        guard Self.spoken(model) != Self.spoken(old) || model.highlighted != old.highlighted else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pending = nil
            if let text = Self.spoken(model), !text.isEmpty { say(text) }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    /// The panel hid: nothing it showed is said.
    public func cancel() {
        pending?.cancel()
        pending = nil
    }

    /// What is said of `model`: its highlighted row, else its status. With voice input's mark on the status, the words
    /// heard so far (they show only in the input line, which isn't an element): said as they come, as when the status
    /// held them. A conversation with no row highlighted (`chatSpoken`): its latest answer, not its first row.
    static func spoken(_ model: PanelModel) -> String? {
        if let index = model.highlighted, model.rows.indices.contains(index) { return label(model.rows[index]) }
        if model.statusIcon != nil, let heard = model.input?.text, !heard.isEmpty { return heard }
        if let chat = model.chat, let said = chatSpoken(model, chat) { return said }
        return model.statusText ?? model.rows.first.map(label)
    }

    /// A conversation with its next question's line selected (`PanelModel.Chat`, no row highlighted; review of 0.7.8:
    /// round 1's question was said): the latest answer as far as it has come in, the row ⇧⏎ inserts after it where
    /// that's another (its version 1), then that the line is selected ("接着问…，已选中"). Nil, and the status is said,
    /// before any of the answer is in ("Answering…") or with an error.
    static func chatSpoken(_ model: PanelModel, _ chat: PanelModel.Chat) -> String? {
        if case .error = model.status { return nil }
        let answer = model.rows.indices.dropFirst(chat.current).first { index in
            guard case .answer? = model.rows[index].chatLine else { return false }
            return !model.rows[index].said.isEmpty
        }
        let rows = [answer, chat.inserts == answer ? nil : chat.inserts].compactMap { $0 }.filter(model.rows.indices.contains)
        guard !rows.isEmpty else { return nil }
        // A line each: VoiceOver pauses between them.
        return (rows.map { label(model.rows[$0]) } + [tr("\(chat.placeholder)，已选中", "\(chat.placeholder) selected")])
            .joined(separator: "\n")
    }

    /// The panel's children: a conversation's button first, where the view draws one (`PanelAccessibilityButton`; its
    /// label and tooltip `PanelModel.Chat.continueButton`'s), a row element per row shown (`rowFrame`: its place in the
    /// view, nil where it isn't laid out), then the status and the footer as text. A row nothing picks but that says why
    /// (`PanelModel.Row.saysWhy`: drawn dimmed, an AI command where AI isn't used, Ask AI with what's in front where the
    /// window can't be read) is disabled, so VoiceOver says it is dimmed, after its text and why.
    public func children(_ model: PanelModel, rowFrame: (Int) -> NSRect?, statusFrame: NSRect?, footerFrame: NSRect?) -> [Any] {
        guard let view else { return [] }
        let button = (view as? PanelAccessibilityButton)?.accessibilityButton
        let rows = model.rows.indices.compactMap { index in rowFrame(index).map { (index, $0) } }
        let key = rows.map(\.1) + [statusFrame ?? .zero, footerFrame ?? .zero, view.bounds, button?.frame ?? .zero]
        if let elements, key == madeFor { return elements }
        var made: [NSAccessibilityElement] = []
        if let button, let shown = model.chat?.continueButton {
            let pressed = PressElement()
            pressed.press = button.press
            pressed.setAccessibilityHelp(shown.hint)
            made.append(element(.button, shown.accessibilityLabel, frame: button.frame, in: view, made: pressed))
        }
        for (index, frame) in rows {
            let row = model.rows[index]
            made.append(element(.row, Self.label(row), frame: frame, in: view, selected: index == model.highlighted, enabled: !row.saysWhy))
        }
        if let status = model.statusText { made.append(element(.staticText, status, frame: statusFrame ?? .zero, in: view)) }
        // The waiting said once: by the status, not again at the footer's start (`spokenFooter`).
        let footer = model.spokenFooter
        if !footer.isEmpty { made.append(element(.staticText, footer, frame: footerFrame ?? .zero, in: view)) }
        (elements, madeFor) = (made, key)
        return made
    }

    private func element(_ role: NSAccessibility.Role, _ label: String, frame: NSRect, in view: NSView, selected: Bool = false,
                         enabled: Bool = true, made element: NSAccessibilityElement = NSAccessibilityElement()) -> NSAccessibilityElement {
        element.setAccessibilityRole(role)
        element.setAccessibilityLabel(label)
        element.setAccessibilityParent(view)
        element.setAccessibilitySelected(selected)
        element.setAccessibilityEnabled(enabled)
        // Its parent's coordinates, from the bottom left as the accessibility frames are.
        let y = view.isFlipped ? view.bounds.height - frame.maxY : frame.minY
        element.setAccessibilityFrameInParentSpace(NSRect(x: frame.minX, y: y, width: frame.width, height: frame.height))
        return element
    }

    /// A button VoiceOver presses (VO-Space): `press`.
    private final class PressElement: NSAccessibilityElement {
        var press: (@MainActor @Sendable () -> Void)?

        override func accessibilityPerformPress() -> Bool {
            guard let press else { return false }
            MainActor.assumeIsolated { press() }
            return true
        }
    }

    /// Says `text` with VoiceOver, where it is on.
    public static func announce(_ text: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
#endif
