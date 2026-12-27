import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    static func caretRect(_ client: IMKTextInput) -> NSRect? {
        caretRect(client, selected: client.selectedRange())
    }

    private static func caretRect(_ client: IMKTextInput, selected: NSRange) -> NSRect? {
        guard selected.location != NSNotFound else { return nil }
        return onScreen(client.firstRect(forCharacterRange: NSRange(location: selected.location, length: 0), actualRange: nil))
    }

    struct CaretRects {
        var caret: NSRect?
        var previous: NSRect?
        var line: NSRect?
        var font: NSFont?
    }

    static func caretRects(_ client: IMKTextInput) -> CaretRects {
        let selected = client.selectedRange()
        var rects = CaretRects(caret: caretRect(client, selected: selected))
        if selected.location != NSNotFound, selected.location > 0 {
            rects.previous = onScreen(
                client.firstRect(forCharacterRange: NSRange(location: selected.location - 1, length: 1), actualRange: nil))
        }
        var line = NSRect.zero
        let attributes = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &line) ?? [:]
        rects.line = onScreen(line)
        rects.font = (attributes[NSAttributedString.Key.font] ?? attributes[NSAttributedString.Key.font.rawValue]) as? NSFont
        return rects
    }

    static func ghostPlace(_ rects: CaretRects, in app: String?) -> GhostOverlay.Place? {
        guard !ChatAppReaders.hasButtonsBesideTheText(app) else { return nil }
        return GhostPlacement.line(rects.line, caret: rects.caret, previous: rects.previous).map {
            GhostOverlay.Place(line: $0.line, x: $0.x, font: rects.font)
        }
    }

    static func onScreen(_ rect: NSRect) -> NSRect? {
        guard rect.height > 1, rect.origin != .zero,
            NSScreen.screens.contains(where: { $0.frame.intersects(rect.insetBy(dx: -2, dy: -2)) })
        else { return nil }
        return rect
    }

    static func describe(_ rect: NSRect?) -> String {
        rect.map { String(format: "x %.1f y %.1f w %.1f h %.1f", $0.minX, $0.minY, $0.width, $0.height) } ?? "none"
    }
}
