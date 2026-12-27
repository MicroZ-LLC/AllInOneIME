import AllInOneIMECore
import AppKit
import SwiftUI

struct SettingsChips<Item: Hashable>: View {
    let items: [Item]
    let name: (Item) -> String
    let firstNote: String?
    var keepsOne = true
    let reorder: ([Item]) -> Void
    let remove: (Item) -> Void
    var move: ((Item, Int) -> Void)? = nil
    @State private var places = ChipPlaces<Item>()
    @State private var dragging: Item?
    @State private var offset = CGSize.zero

    var body: some View {
        ChipLines(spacing: 6) {
            ForEach(items, id: \.self) { item in
                chip(item)
                    .background(
                        GeometryReader { geometry in
                            Color.clear.preference(key: ChipFrames.self, value: [AnyHashable(item): geometry.frame(in: .global)])
                        }
                    )
                    .offset(dragging == item ? offset : .zero)
                    .zIndex(dragging == item ? 1 : 0)
                    .opacity(dragging == item ? 0.8 : 1)
            }
        }
        .padding(1)
        .onPreferenceChange(ChipFrames.self) { all in
            places.now = Dictionary(uniqueKeysWithValues: all.compactMap { key, frame in (key.base as? Item).map { ($0, frame) } })
        }
        .animation(.easeOut(duration: 0.15), value: items)
    }

    private func chip(_ item: Item) -> some View {
        let first = item == items.first && firstNote != nil
        let label = first && items.count > 1 ? name(item) + " · " + (firstNote ?? "") : name(item)
        return HStack(spacing: 2) {
            Text(label).lineLimit(1).truncationMode(.middle).foregroundStyle(first ? .primary : .secondary)
                .overlay {
                    if items.count > 1 {
                        DragHandle(
                            onChanged: { moved in
                                if dragging == nil { places.atRest = places.now }
                                dragging = item
                                offset = moved
                            },
                            onEnded: { point in
                                let moved = ChipOrder.moved(item, in: items, to: point) { places.atRest[$0] }
                                dragging = nil
                                offset = .zero
                                if moved != items { reorder(moved) }
                            })
                    }
                }
            if items.count > 1 || !keepsOne {
                Button {
                    remove(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .help(tr("移除\(name(item))", "Remove \(name(item))"))
                .accessibilityLabel(tr("移除\(name(item))", "Remove \(name(item))"))
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color.secondary.opacity(first ? 0.22 : 0.1), in: Capsule())
        .help(firstNote.map { tr("拖动排序，第一个是\($0)", "Drag to reorder; the first is \($0)") } ?? tr("拖动排序", "Drag to reorder"))
        .contextMenu {
            if let move, items.count > 1 {
                Button(tr("左移", "Move Left")) { move(item, -1) }.disabled(item == items.first)
                Button(tr("右移", "Move Right")) { move(item, 1) }.disabled(item == items.last)
            }
        }
        .accessibilityActions {
            if let move, items.count > 1 {
                if item != items.first { Button(tr("左移", "Move Left")) { move(item, -1) } }
                if item != items.last { Button(tr("右移", "Move Right")) { move(item, 1) } }
            }
        }
    }
}

struct ChipLines: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.lines(subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity, spacing: spacing).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        for (view, frame) in zip(subviews, Self.lines(sizes, width: bounds.width, spacing: spacing).frames) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                proposal: ProposedViewSize(frame.size))
        }
    }

    static func lines(_ sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for size in sizes {
            let shown = CGSize(width: min(size.width, width), height: size.height)
            if x > 0, x + shown.width > width + 0.5 { (x, y, lineHeight) = (0, y + lineHeight + spacing, 0) }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: shown))
            widest = max(widest, x + shown.width)
            x += shown.width + spacing
            lineHeight = max(lineHeight, shown.height)
        }
        return (frames, CGSize(width: widest, height: y + lineHeight))
    }
}

private struct DragHandle: NSViewRepresentable {
    var onChanged: (CGSize) -> Void
    var onEnded: (CGPoint) -> Void

    func makeNSView(context: Context) -> HandleView { HandleView() }

    func updateNSView(_ view: HandleView, context: Context) {
        view.onChanged = onChanged
        view.onEnded = onEnded
    }

    final class HandleView: NSView {
        var onChanged: ((CGSize) -> Void)?
        var onEnded: ((CGPoint) -> Void)?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func mouseDown(with event: NSEvent) {
            let start = event.locationInWindow, height = window?.contentView?.frame.height ?? 0
            var moved = false
            while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                let point = next.locationInWindow, by = CGSize(width: point.x - start.x, height: start.y - point.y)
                if next.type == .leftMouseUp {
                    if moved { onEnded?(CGPoint(x: point.x, y: height - point.y)) }
                    break
                }
                if max(abs(by.width), abs(by.height)) > 3 { moved = true }
                if moved {
                    NSCursor.closedHand.set()
                    onChanged?(by)
                }
            }
            window?.invalidateCursorRects(for: self)
        }
    }
}

private final class ChipPlaces<Item: Hashable> {
    var now: [Item: CGRect] = [:]
    var atRest: [Item: CGRect] = [:]
}

private struct ChipFrames: PreferenceKey {
    static let defaultValue: [AnyHashable: CGRect] = [:]
    static func reduce(value: inout [AnyHashable: CGRect], nextValue: () -> [AnyHashable: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

enum ChipOrder {
    static func moved<Item: Equatable>(_ item: Item, in items: [Item], to point: CGPoint, frame: (Item) -> CGRect?) -> [Item] {
        var result = items.filter { $0 != item }
        func away(_ place: CGRect) -> CGFloat { max(place.minY - point.y, point.y - place.maxY, 0) }
        let nearest = items.compactMap(frame).min { away($0) < away($1) }
        let y = nearest.map { min(max(point.y, $0.minY), $0.maxY) } ?? point.y
        let index = result.filter { other in
            guard let place = frame(other) else { return false }
            return place.maxY < y || place.minY <= y && place.midX < point.x
        }.count
        result.insert(item, at: index)
        return result
    }

    static func moved<Item: Equatable>(_ item: Item, in items: [Item], to x: CGFloat, midX: (Item) -> CGFloat?) -> [Item] {
        moved(item, in: items, to: CGPoint(x: x, y: 0)) { midX($0).map { CGRect(x: $0, y: 0, width: 0, height: 0) } }
    }
}
