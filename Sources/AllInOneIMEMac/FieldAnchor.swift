import AppKit
import InputMethodKit

public enum FieldAnchor {
    public struct Placed: Equatable, Sendable {
        public var told: CGRect
        public var placement: PanelAnchor.Placement
        public var dropped: CGRect?

        public init(told: CGRect, placement: PanelAnchor.Placement) {
            (self.told, self.placement) = (told, placement)
        }
    }

    @MainActor
    public static func place(in client: IMKTextInput, app: String?, selection: Range<Int>?, memory: inout PanelAnchor.Memory,
                             lastByApp: inout [String: CGRect], screens: [CGRect], pointer: () -> CGPoint,
                             accessibility: (_ page: Bool) -> PanelAnchor.Accessibility?) -> Placed {
        let (told, edges) = Self.asked(client, selection: selection, screens: screens, memory: memory)
        let needsPage = memory.page == nil
        var placement = memory.place(told, screens: screens, edges: edges) { accessibility(needsPage) }
        var dropped: CGRect?
        if placement.source == .told, let previous = lastByApp[app ?? ""], !PanelAnchor.onScreen(previous, screens: screens) {
            PanelAnchor.log.notice("panel anchor: the app's last rect is on no screen now (\(screens.count) screens), dropped")
            (lastByApp[app ?? ""], dropped) = (nil, previous)
        }
        if placement.source == .field {
            lastByApp[app ?? ""] = placement.rect
        } else if placement.source == .told, let previous = lastByApp[app ?? ""] {
            placement = PanelAnchor.Placement(rect: previous, source: .last)
        } else if placement.source == .told, let rect = pointerAnchor(pointer, in: memory.window, screens: screens) {
            placement = PanelAnchor.Placement(rect: rect, source: .last)
        }
        var placed = Placed(told: told, placement: placement)
        placed.dropped = dropped
        return placed
    }

    @MainActor
    private static func asked(_ client: IMKTextInput, selection: Range<Int>?, screens: [CGRect],
                              memory: PanelAnchor.Memory) -> (rect: CGRect, edges: Bool) {
        func trusted(_ rect: CGRect, edges: Bool) -> Bool {
            PanelAnchor.trusted(rect, screens: screens, window: memory.window, page: memory.page, edges: edges)
        }
        let told = Self.told(client, selection: selection)
        if trusted(told, edges: true) { return (told, true) }
        guard let caret = caretAnchor(client) else { return (told, true) }
        return (!trusted(told, edges: false) && trusted(caret, edges: false) ? caret : told, false)
    }

    @MainActor
    public static func reasked(in client: IMKTextInput, selection: Range<Int>?, memory: inout PanelAnchor.Memory,
                               screens: [CGRect]) -> (rect: CGRect?, told: CGRect) {
        let caret = caretAnchor(client)
        let told = caret ?? Self.told(client, selection: selection)
        return (memory.reasked(told, screens: screens, edges: caret == nil), told)
    }

    @MainActor
    public static func told(_ client: IMKTextInput, selection: Range<Int>?) -> CGRect {
        if let range = selection, !range.isEmpty {
            let rect = client.firstRect(forCharacterRange: NSRange(location: range.upperBound - 1, length: 1), actualRange: nil)
            if rect != .zero { return rect }
        }
        var lineRect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        return lineRect
    }

    @MainActor
    public static func caretAnchor(_ client: IMKTextInput) -> CGRect? {
        guard let caret = caretRect(client), caret.height > 1 else { return nil }
        return CGRect(x: caret.minX, y: caret.minY - caret.height, width: 1, height: caret.height)
    }

    @MainActor
    public static func caretRect(_ client: IMKTextInput) -> CGRect? {
        let marked = client.markedRange()
        let caret = marked.location != NSNotFound && marked.length > 0 ? NSMaxRange(marked) : client.selectedRange().location
        guard caret != NSNotFound else { return nil }
        let rect = client.firstRect(forCharacterRange: NSRange(location: caret, length: 0), actualRange: nil)
        return rect == .zero ? nil : rect
    }

    public static func pointerAnchor(_ pointer: () -> CGPoint, in window: CGRect?, screens: [CGRect]) -> CGRect? {
        guard let window else { return nil }
        let pointer = pointer()
        let rect = CGRect(x: pointer.x, y: pointer.y - 9, width: 1, height: 18)
        guard window.insetBy(dx: 8, dy: 8).contains(pointer), pointer.y < window.maxY - 120,
              PanelAnchor.trusted(rect, screens: screens, window: window) else { return nil }
        return rect
    }
}
