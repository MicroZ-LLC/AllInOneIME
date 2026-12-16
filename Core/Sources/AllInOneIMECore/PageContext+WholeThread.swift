import Foundation

// MARK: - A message box's thread read whole

/// The shell reads a page's visible part (`PageContext.make`); with the caret in a message box it reads the box's thread
/// or pane again whole, what is scrolled out of view too (`readWhole`): a long mail's start, scrolled away above the reply
/// box under it, goes with it. Chrome keeps such elements in its tree, pinned to the window's edge with a height of 1 or
/// less: their text is read in the order of the tree, a block a line (`wholeBlockRoles`), never by where they are.
extension PageContext {
    /// The elements that start a line of their own where they are out of view (no place to tell lines by).
    static let wholeBlockRoles: Set = ["AXGroup", "AXParagraph", "AXHeading", "AXList", "AXListItem", "AXRow", "AXCell",
                                       "AXTable", "AXArticle", "AXBlockquote"]

    /// Whether `node` is out of view as Chrome tells it: pinned to the window's edge, 1 pixel high or less.
    static func isPinned(_ node: PageNode) -> Bool { node.frame.map { $0.height <= 1 } ?? false }

    /// The scope's own node read whole (`whole`): the way to the box in it, and where in its lines (`reading`'s) the
    /// message the box answers starts (`messageStart`); nil where the box isn't in it (a read cut short before it, a
    /// tree that changed): the thread is then what was in view, as before.
    static func wholeRead(_ whole: PageNode) -> (way: [Int], read: (lines: [String], box: Range<Int>?), start: Int?)? {
        guard let way = indexPath(to: { $0.focused && $0.isField }, in: whole) else { return nil }
        let read = reading(whole, viewport: nil, limit: .max, field: way, buttons: false)
        return (way, read, messageStart(in: whole, way: way, read: read))
    }

    /// The line of `read` (`whole`'s, `way` the way to its box) where the message the box answers starts. Climbing from
    /// the box, the first level whose children before its branch hold `threadBefore` characters (panes not counted, as
    /// `scope` counts them), some its own; of those children, the message is the last holding `threadBefore` characters
    /// (else the last showing text: collapsed rows, a short reply), and inside a list of them (Gmail's messages: a list
    /// even for one mail) or a wrapper of one, its last such item (`latest`). Its lines to the box, read on their own (the
    /// level with the children before it left out), counted back from the box. Nil where there is none.
    static func messageStart(in whole: PageNode, way: [Int], read: (lines: [String], box: Range<Int>?)) -> Int? {
        guard let box = read.box else { return nil }
        var nodes = [whole]
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        var before = 0
        for level in stride(from: nodes.count - 2, through: 0, by: -1) {
            let beside = nodes[level].children[..<way[level]]
            let own = beside.reduce(0) { $0 + besideCount($1, nil) }
            before += own
            guard before >= threadBefore, own > 0, let index = latest(in: nodes[level], before: way[level]) else { continue }
            var trimmed = nodes[level]
            trimmed.children[index] = latestOnly(trimmed.children[index])
            trimmed.children.removeFirst(index)
            let inner = reading(trimmed, viewport: nil, limit: .max, field: [way[level] - index] + way[(level + 1)...],
                                buttons: false)
            return inner.box.map { max(0, box.lowerBound - $0.lowerBound) }
        }
        return nil
    }

    /// The index of the latest message among `node`'s children before `before` (all of them: nil): the last that holds
    /// `threadBefore` characters, else the last that shows text, never a pane.
    static func latest(in node: PageNode, before: Int? = nil) -> Int? {
        let indices = node.children.indices.prefix(before ?? node.children.count)
        let counts = indices.map { besideCount(node.children[$0], nil) }
        return counts.lastIndex { $0 >= threadBefore } ?? counts.lastIndex { $0 > 0 }
    }

    /// `node` with what comes before its latest message left out, inside a list of messages or a wrapper of one item:
    /// a list's (`listRoles`) earlier items, down to the message itself.
    static func latestOnly(_ node: PageNode) -> PageNode {
        let shown = node.children.filter { besideCount($0, nil) > 0 }
        guard listRoles.contains(node.role) || shown.count == 1, let index = latest(in: node) else { return node }
        var node = node
        node.children[index] = latestOnly(node.children[index])
        node.children.removeFirst(index)
        return node
    }

    /// `nearBox`, where the message the box answers starts at `start` and doesn't fit whole: its start and its end,
    /// nearest the box, half the room each, a line "…" between them, then the box's lines. Nil where nothing needs it
    /// (no start, the message kept whole by `nearBox`, the box's own lines filling the room).
    static func headAndEnd(_ lines: [String], box: Range<Int>, limit: Int, start: Int?,
                           near: (lines: [String], box: Range<Int>)) -> (lines: [String], box: Range<Int>)? {
        guard let start, start < box.lowerBound else { return nil }
        let message = box.lowerBound - start
        // Kept whole: every line of it, its first one not cut.
        if near.box.lowerBound > message || (near.box.lowerBound == message && near.lines.first == lines[start]) { return nil }
        let own = Array(lines[box]), ownCount = own.joined(separator: "\n").count
        let room = limit - ownCount - (own.isEmpty ? 0 : 1) - 2  // the "…" line and its line break
        guard room > 2 else { return nil }
        // `whole`: the lines of the head kept whole; a line cut there has its end read for the end too.
        var head: [String] = [], used = 0, whole = 0
        for line in lines[start..<box.lowerBound] {
            let left = room / 2 - used - (head.isEmpty ? 0 : 1)
            guard line.count <= left else {
                if head.isEmpty, left > 0 { head = [clip(line, left)]; used = head[0].count }
                break
            }
            head.append(line)
            used += line.count + (head.count > 1 ? 1 : 0)
            whole += 1
        }
        var end: [String] = []
        for line in lines[(start + whole)..<box.lowerBound].reversed() {
            let left = room - used - 1 - end.reduce(0) { $0 + $1.count + 1 }
            guard line.count <= left else {
                if end.isEmpty, left > 0 { end = [String(line.suffix(left))] }
                break
            }
            end.insert(line, at: 0)
        }
        let kept = head + ["…"] + end
        return (kept + own, kept.count..<kept.count + own.count)
    }
}
