import AllInOneIMECore
import AppKit

/// Text selected with the mouse in a conversation drawn as a chat (owner, 0.7.8): a drag over a message (what the user
/// asked, an answer, a version, the original) selects the part dragged over, within the message it started in (past it,
/// up to its start or end); the badges, numbers, labels and the header never. A press on a conversation's row is followed
/// until the button goes up (`ChatPanelLook.mouse`): moved a few points, it is a drag, which never picks; else a click,
/// which picks the row as a click always did (now as the button goes up) and takes a selection away. Dragged past the
/// top or bottom of the rows shown, they move along with each move of the mouse (not while it is held still). The panel
/// stays as it is: never key, the app keeping the focus (`CandidatePanel`), and a press on it is no click elsewhere
/// (`InputController.watchPointerDowns` never sees this process's windows). What is selected is the session's
/// (`SessionEvent.selectText`); the panel draws it from the model (`PanelModel.Chat.selection`), and while dragging from
/// the press. Where a point is in the text is read from the very text and box the row is drawn with (`chatDrawn`), laid
/// out the same way: wrapped lines, emoji, Chinese, an earlier round's line cut to fit.
extension CandidateView {
    /// A press on a conversation's row, followed until the button goes up: where it went down, on which row and where in
    /// its message (`anchor`, Characters of `Row.said`), whether it has moved far enough to be a drag, and what that
    /// covers so far. One at a time: there is one mouse.
    struct ChatPress {
        weak var view: CandidateView?
        var point: NSPoint
        var row: Int
        var anchor: Int
        var dragging = false
        var selection: ChatTextSelection?
    }

    static var chatPress: ChatPress?
    /// How far the mouse moves with the button down before it is a drag, not a click.
    static let chatDragThreshold: CGFloat = 3

    /// The selection's color behind text, light or dark, as the design has it.
    var chatSelectionFill: NSColor { NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.4 : 0.28) }

    /// The part of row `index`'s message drawn selected: the drag's while one goes on (the selection before it isn't
    /// shown meanwhile), else the model's.
    func chatSelectionRange(_ index: Int) -> Range<Int>? {
        if let press = Self.chatPress, press.view === self, press.dragging {
            return press.selection?.row == index ? press.selection?.range : nil
        }
        guard let selected = model.chat?.selection, selected.row == index else { return nil }
        return selected.range
    }

    /// A mouse down, drag or up on the panel showing a conversation (`ChatPanelLook.mouse`): whether it is the press on a
    /// row this follows (false: the panel does with it what it did, a click on the line of input, on where the
    /// conversation can go on).
    func chatMouse(_ event: NSEvent) -> Bool {
        let point = convert(event.locationInWindow, from: nil)
        switch event.type {
        case .leftMouseDown:
            return chatMouseDown(at: point, control: event.modifierFlags.contains(.control))
        case .leftMouseDragged:
            chatMouseDragged(to: point)
        case .leftMouseUp:
            chatMouseUp(at: point)
        default:
            return false
        }
        return true
    }

    private func chatMouseDown(at point: NSPoint, control: Bool) -> Bool {
        Self.chatPress = nil
        // Elsewhere on the panel (and a Control-click, a right-click): a selection goes, and the click does what it did.
        guard !control, let index = chatRow(at: point) else {
            if model.chat?.selection != nil { pointer.textSelected(nil) }
            return false
        }
        Self.chatPress = ChatPress(view: self, point: point, row: index, anchor: chatOffset(at: point, row: index))
        return true
    }

    private func chatMouseDragged(to point: NSPoint) {
        guard var press = Self.chatPress, press.view === self, model.rows.indices.contains(press.row) else { return }
        if !press.dragging, hypot(point.x - press.point.x, point.y - press.point.y) < Self.chatDragThreshold { return }
        press.dragging = true
        scrollChat(following: point)
        let head = chatOffset(at: point, row: press.row)
        let range = min(press.anchor, head)..<max(press.anchor, head)
        press.selection = range.isEmpty ? nil : model.rows[press.row].copiedText(range).map {
            ChatTextSelection(row: press.row, range: range, text: $0)
        }
        Self.chatPress = press
        needsDisplay = true
    }

    private func chatMouseUp(at point: NSPoint) {
        guard let press = Self.chatPress, press.view === self else { return }
        defer {
            Self.chatPress = nil
            needsDisplay = true
        }
        // A drag never picks: what it covered is the selection now (nothing: the one before goes too).
        if press.dragging { return pointer.textSelected(press.selection) }
        if model.chat?.selection != nil { pointer.textSelected(nil) }
        guard bounds.contains(point), rowsClip?.contains(point) ?? true else { return }
        if let index = CandidateLayout.row(at: point, frames: rowLayouts.map(\.frame), rows: model.rows, clicked: true) {
            pointer.clicked(index)
        }
    }

    /// The conversation's row at `point`, in view (its message, badge or number): any of them, pickable or not.
    private func chatRow(at point: NSPoint) -> Int? {
        guard bounds.contains(point), rowsClip?.contains(point) ?? true else { return nil }
        return rowLayouts.indices.first { $0 < model.rows.count && model.rows[$0].chatLine != nil && rowLayouts[$0].frame.contains(point) }
    }

    /// Dragged past the top or bottom of the rows shown (a conversation taller than the panel): they move that way, by
    /// as much as the mouse is past them (a row's height at most a move), as the wheel moves them (`scrolled`).
    private func scrollChat(following point: NSPoint) {
        guard let clip = rowsClip, overflow > 0 else { return }
        let past = point.y < clip.minY ? point.y - clip.minY : point.y > clip.maxY ? point.y - clip.maxY : 0
        guard past != 0 else { return }
        scrollRows(by: max(min(past, 24), -24))
    }

    /// Where `point` falls in row `index`'s message, as a boundary between its Characters (`Row.said`): above the text its
    /// start, below it its end (a drag past the message), else the boundary nearest it on the line it is on, as drawn.
    func chatOffset(at point: NSPoint, row index: Int) -> Int {
        guard model.rows.indices.contains(index), rowLayouts.indices.contains(index) else { return 0 }
        let row = model.rows[index], layout = rowLayouts[index], said = row.said
        let drawn = chatDrawn(row, index: index, layout: layout)
        if point.y < drawn.frame.minY { return 0 }
        if point.y >= drawn.frame.maxY { return said.count }
        // The part of the drawn text that is the message: not the caret or the comment after it, nor past where a line
        // cut to fit ends ("…").
        let full = (said as NSString).length
        let shown = drawn.text.length < chatDrawnLength(row) ? min(full, drawn.text.length - 1) : full
        let boundary = Self.laidOut(drawn.text, width: drawn.frame.width) { layout, container in
            guard layout.numberOfGlyphs > 0 else { return 0 }
            var fraction: CGFloat = 0
            let local = NSPoint(x: point.x - drawn.frame.minX, y: point.y - drawn.frame.minY)
            let glyph = layout.glyphIndex(for: local, in: container, fractionOfDistanceThroughGlyph: &fraction)
            let characters = layout.characterRange(forGlyphRange: NSRange(location: glyph, length: 1), actualGlyphRange: nil)
            return fraction < 0.5 ? characters.lowerBound : characters.upperBound
        }
        return Self.characterOffset(utf16: min(boundary, shown), in: said)
    }

    /// The length (UTF-16) of row `row`'s text drawn whole, not cut to fit: a row drawn shorter was cut.
    private func chatDrawnLength(_ row: PanelModel.Row) -> Int {
        let caret = row.isComplete ? 0 : (row.said.isEmpty ? 1 : 2)
        return (row.said as NSString).length + caret + (row.comment.isEmpty ? 0 : 2 + (row.comment as NSString).length)
    }

    /// `text` laid out as `draw(with:options:)` lays it out in a box `width` wide (`usesLineFragmentOrigin`,
    /// `usesFontLeading`, no padding), for `body` to read.
    static func laidOut<T>(_ text: NSAttributedString, width: CGFloat, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.usesFontLeading = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

    /// The Characters of `text` before the UTF-16 boundary `offset`, rounded to the nearest whole Character (one that
    /// starts before it and ends after counts when the offset is past its middle).
    static func characterOffset(utf16 offset: Int, in text: String) -> Int {
        var count = 0, position = 0
        for character in text {
            let width = character.utf16.count
            if position + width > offset { return offset - position > width / 2 ? count + 1 : count }
            position += width
            count += 1
        }
        return count
    }

    /// `range` (Characters of `text`) as an NSRange of its UTF-16; nil past its end.
    static func utf16Range(_ range: Range<Int>, in text: String) -> NSRange? {
        guard range.lowerBound >= 0, range.upperBound <= text.count else { return nil }
        let start = text.index(text.startIndex, offsetBy: range.lowerBound), end = text.index(start, offsetBy: range.count)
        return NSRange(start..<end, in: text)
    }
}
