import AllInOneIMECore
import AppKit

extension CandidateView {
    struct ChatPress {
        weak var view: CandidateView?
        var point: NSPoint
        var row: Int
        var anchor: Int
        var dragging = false
        var range: Range<Int>?
        var text: ChatHitText?
    }

    final class ChatHitText {
        let row: PanelModel.Row
        let highlighted: Bool
        let widths: NSSize
        let message: Int
        let storage: NSTextStorage
        let layout = NSLayoutManager()
        let container: NSTextContainer

        init(_ drawn: (text: NSAttributedString, frame: NSRect), row: PanelModel.Row, highlighted: Bool, widths: NSSize, message: Int) {
            (self.row, self.highlighted, self.widths, self.message) = (row, highlighted, widths, message)
            storage = NSTextStorage(attributedString: drawn.text)
            container = CandidateView.textContainer(width: drawn.frame.width)
            layout.usesFontLeading = true
            layout.addTextContainer(container)
            storage.addLayoutManager(layout)
            CandidateView.chatLayoutsMade += 1
        }

        func fits(_ row: PanelModel.Row, highlighted: Bool, widths: NSSize) -> Bool {
            highlighted == self.highlighted && widths == self.widths && row == self.row
        }
    }

    static var chatPress: ChatPress?
    static var chatLayoutsMade = 0
    static let chatDragThreshold: CGFloat = 3

    var chatSelectionFill: NSColor { NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.4 : 0.28) }

    func chatSelectionRange(_ index: Int) -> Range<Int>? {
        if let press = Self.chatPress, press.view === self, press.dragging {
            return press.row == index ? press.range : nil
        }
        guard let selected = model.chat?.selection, selected.row == index else { return nil }
        return selected.range
    }

    override func mouseDragged(with event: NSEvent) { _ = chatLook?.mouse(self, event) }
    override func mouseUp(with event: NSEvent) { _ = chatLook?.mouse(self, event) }

    func chatMouse(_ event: NSEvent?) -> Bool {
        guard let event else {
            if Self.chatPress?.view === self || Self.chatPress?.view == nil { Self.chatPress = nil }
            return false
        }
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
        guard !control, let index = chatRow(at: point) else {
            if model.chat?.selection != nil { pointer.textSelected(nil) }
            return false
        }
        let text = chatHitText(index, kept: nil)
        Self.chatPress = ChatPress(view: self, point: point, row: index, anchor: chatOffset(at: point, row: index, in: text), text: text)
        return true
    }

    private func chatMouseDragged(to point: NSPoint) {
        guard var press = Self.chatPress, press.view === self, model.rows.indices.contains(press.row) else { return }
        if !press.dragging, hypot(point.x - press.point.x, point.y - press.point.y) < Self.chatDragThreshold { return }
        let started = !press.dragging, shift = rowsShift
        press.dragging = true
        scrollChat(following: point)
        press.text = chatHitText(press.row, kept: press.text)
        let head = chatOffset(at: point, row: press.row, in: press.text)
        let range = min(press.anchor, head)..<max(press.anchor, head), before = press.range
        press.range = range.isEmpty ? nil : range
        Self.chatPress = press
        if started || shift != rowsShift {
            needsDisplay = true
        } else if press.range != before, rowLayouts.indices.contains(press.row) {
            setNeedsDisplay(rowLayouts[press.row].frame)
        }
    }

    private func chatMouseUp(at point: NSPoint) {
        guard let press = Self.chatPress, press.view === self else { return }
        defer {
            Self.chatPress = nil
            needsDisplay = true
        }
        if press.dragging {
            let row = model.rows.indices.contains(press.row) ? model.rows[press.row] : nil
            let selected = press.range.flatMap { range in
                row?.copiedText(range).map { ChatTextSelection(row: press.row, range: range, text: $0) }
            }
            return pointer.textSelected(selected)
        }
        if model.chat?.selection != nil { pointer.textSelected(nil) }
        guard bounds.contains(point), rowsClip?.contains(point) ?? true else { return }
        if let index = CandidateLayout.row(at: point, frames: rowLayouts.map(\.frame), rows: model.rows, clicked: true) {
            pointer.clicked(index)
        }
    }

    private func chatRow(at point: NSPoint) -> Int? {
        guard bounds.contains(point), rowsClip?.contains(point) ?? true else { return nil }
        return rowLayouts.indices.first { $0 < model.rows.count && model.rows[$0].chatLine != nil && rowLayouts[$0].frame.contains(point) }
    }

    private func scrollChat(following point: NSPoint) {
        guard let clip = rowsClip, overflow > 0 else { return }
        let past = point.y < clip.minY ? point.y - clip.minY : point.y > clip.maxY ? point.y - clip.maxY : 0
        guard past != 0 else { return }
        scrollRows(by: max(min(past, 24), -24))
    }

    private func chatHitText(_ index: Int, kept: ChatHitText?) -> ChatHitText? {
        guard model.rows.indices.contains(index), rowLayouts.indices.contains(index) else { return nil }
        let row = model.rows[index], layout = rowLayouts[index], highlighted = index == model.highlighted
        let widths = NSSize(width: layout.textFrame.width, height: layout.frame.width)
        if let kept, kept.fits(row, highlighted: highlighted, widths: widths) { return kept }
        let drawn = chatDrawn(row, index: index, layout: layout)
        let full = (row.said as NSString).length
        let message = drawn.text.length < chatDrawnLength(row) ? min(full, drawn.text.length - 1) : full
        return ChatHitText(drawn, row: row, highlighted: highlighted, widths: widths, message: message)
    }

    private func chatOffset(at point: NSPoint, row index: Int, in text: ChatHitText?) -> Int {
        guard let text, rowLayouts.indices.contains(index) else { return 0 }
        let frame = rowLayouts[index].textFrame, said = text.row.said
        if point.y < frame.minY { return 0 }
        if point.y >= frame.maxY { return said.count }
        guard text.layout.numberOfGlyphs > 0 else { return 0 }
        var fraction: CGFloat = 0
        let local = NSPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        let glyph = text.layout.glyphIndex(for: local, in: text.container, fractionOfDistanceThroughGlyph: &fraction)
        let characters = text.layout.characterRange(forGlyphRange: NSRange(location: glyph, length: 1), actualGlyphRange: nil)
        let boundary = fraction < 0.5 ? characters.lowerBound : characters.upperBound
        return Self.characterOffset(utf16: min(boundary, text.message), in: said)
    }

    private func chatDrawnLength(_ row: PanelModel.Row) -> Int {
        let caret = row.isComplete ? 0 : (row.said.isEmpty ? 1 : 2)
        return (row.said as NSString).length + caret + (row.comment.isEmpty ? 0 : 2 + (row.comment as NSString).length)
    }

    static func laidOut<T>(_ text: NSAttributedString, width: CGFloat, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager(), container = textContainer(width: width)
        layout.usesFontLeading = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

    static func textContainer(width: CGFloat) -> NSTextContainer {
        let container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        return container
    }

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

    static func utf16Range(_ range: Range<Int>, in text: String) -> NSRange? {
        guard range.lowerBound >= 0, range.upperBound <= text.count else { return nil }
        let start = text.index(text.startIndex, offsetBy: range.lowerBound), end = text.index(start, offsetBy: range.count)
        return NSRange(start..<end, in: text)
    }
}
