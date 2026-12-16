import Foundation

// MARK: - A message box's thread read whole

/// The shell reads a page's visible part (`PageContext.make`); with the caret in a message box it reads the box's thread
/// or pane again whole, what is scrolled out of view too (`readWhole`): a long mail's start, scrolled away above the reply
/// box under it, goes with it. Chrome keeps such elements in its tree, pinned to the window's edge with a height of 1 or
/// less: their text is read in the order of the tree, a block a line (`wholeBlockRoles`), never by where they are.
extension PageContext {
    /// The most text of a message's header before its body (sender, address, date, "to me"), taken with the message:
    /// under a collapsed message's row (its sender, a snippet, its date), so an older message isn't taken for it.
    static let headerAtMost = 100
    /// The elements that start a line of their own where they are out of view (no place to tell lines by).
    static let wholeBlockRoles: Set = ["AXGroup", "AXParagraph", "AXHeading", "AXList", "AXListItem", "AXRow", "AXCell",
                                       "AXTable", "AXArticle", "AXBlockquote"]

    /// Whether `node` is out of view as Chrome tells it: pinned to the window's edge, 1 pixel high or less.
    static func isPinned(_ node: PageNode) -> Bool { node.frame.map { $0.height <= 1 } ?? false }

    /// Whether the read of `scope` asks for its node read whole (`PageContext.make`'s `readWhole`): a thread's (messages
    /// before the box), not a box's own pane, a dialog, a frame or the page, nor one read after the page's main landmark;
    /// and only where something of it before the box is out of `viewport` (an element scrolled away, or the place the
    /// shell kept of one it left out): with all of it on screen, a whole read holds nothing more.
    static func takesWhole(_ scope: Scope, viewport: CGRect?) -> Bool {
        guard scope.thread, scope.main == nil, scope.node.role != "AXWebArea",
              !dialogSubroles.contains(scope.node.subrole ?? "") else { return false }
        var away = false
        func walk(_ node: PageNode) -> Bool {  // true at the box: stop
            if node.focused && node.isField { return true }
            if !onScreen(node, viewport) { away = true }
            return node.children.contains(where: walk)
        }
        _ = walk(scope.node)
        return away
    }

    /// The scope's own node read whole (`whole`): the way to the box in it, and where in its lines (`reading`'s) the
    /// message the box answers starts (`messageStart`); nil where it isn't `scope`'s node (another role, the box at
    /// another depth: the tree changed) or the box isn't in it (a read cut short before it): the thread is then what was
    /// in view, as before.
    static func wholeRead(_ whole: PageNode, as scope: Scope) -> (way: [Int], read: (lines: [String], box: Range<Int>?), start: Int?)? {
        guard whole.role == scope.node.role, let way = indexPath(to: { $0.focused && $0.isField }, in: whole),
              way.count == scope.way.count else { return nil }
        let read = reading(whole, viewport: nil, limit: .max, field: way, buttons: false)
        return (way, read, messageStart(in: whole, way: way, read: read))
    }

    /// The line of `read` (`whole`'s, `way` the way to its box) where the message the box answers starts. Climbing from
    /// the box, the first level whose children before its branch hold `threadBefore` characters (panes not counted, as
    /// `scope` counts them), some its own; of those children, the message is the last holding `threadBefore` characters
    /// with no more than a label after it (`latest`), its header with it (`headerAtMost`: the short children right before
    /// it, where the reply form is inside the message's own container), and inside a list of messages its latest item
    /// (`latestOnly`). Its lines to the box, read on their own (the level with the children before it left out), counted
    /// back from the box. Nil where there is none (a chat's short messages, a long old post under newer short ones).
    static func messageStart(in whole: PageNode, way: [Int], read: (lines: [String], box: Range<Int>?)) -> Int? {
        guard let box = read.box else { return nil }
        var nodes = [whole]
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        var before = 0
        for level in stride(from: nodes.count - 2, through: 0, by: -1) {
            let beside = nodes[level].children[..<way[level]]
            let own = beside.reduce(0) { $0 + besideCount($1, nil) }
            before += own
            guard before >= threadBefore, own > 0 else { continue }
            guard let index = latest(in: nodes[level], before: way[level], count: { besideCount($0, nil) }) else { return nil }
            // A run of short items is a chat's messages only where nothing but a heading or a label lies beside it: beside
            // a mail's header it is the mail's paragraphs.
            let others = beside.indices.filter { $0 != index }.map { beside[$0] }.filter { !isPane($0, nil) }
            guard let message = latestOnly(nodes[level].children[index], runs: labelsOnly(others, nil)) else { return nil }
            var trimmed = nodes[level], first = index, header = 0
            // Its header before it, where it is the message itself, not the latest of a list's (the list's start isn't it).
            let undivided = message == trimmed.children[index]
            trimmed.children[index] = message
            while undivided, first > 0, header + visibleCount(trimmed.children[first - 1], nil) <= headerAtMost {
                header += visibleCount(trimmed.children[first - 1], nil)
                first -= 1
            }
            trimmed.children.removeFirst(first)
            let inner = reading(trimmed, viewport: nil, limit: .max, field: [way[level] - first] + way[(level + 1)...],
                                buttons: false)
            return inner.box.map { max(0, box.lowerBound - $0.lowerBound) }
        }
        return nil
    }

    /// The index of the message the box answers among `node`'s children before `before` (all of them: nil), their text
    /// told by `count`: the last holding `threadBefore` characters, with at most a label (`labelsAtMost` characters) after
    /// it. Nil where more follows it (a chat's or a forum's short messages after a long one: what's nearest the box goes
    /// then) or none holds that much.
    static func latest(in node: PageNode, before: Int? = nil, count: (PageNode) -> Int) -> Int? {
        let counts = node.children.prefix(before ?? node.children.count).map(count)
        guard let index = counts.lastIndex(where: { $0 >= threadBefore }),
              counts[(index + 1)...].reduce(0, +) <= labelsAtMost else { return nil }
        return index
    }

    /// The message `node` holds, what comes before it left out: inside a list of messages (`listRoles`: Gmail's, even for
    /// one mail) its latest item (`latest`), inside a wrapper of one child that child, down to the message itself; its
    /// text all counted (`visibleCount`: a mail's layout tables, its header's among them, are the mail's). With `runs`
    /// (`node` the climb's own choice, nothing but a label beside it), a run of short items is a list of messages too,
    /// whatever its role (a chat's plain groups), through wrappers of one child too; never inside a list's item or a
    /// node of several children (a mail's short paragraphs beside its header, a layout table's rows).
    /// Nil: a list with no such item (a chat's short messages).
    static func latestOnly(_ node: PageNode, runs: Bool = false) -> PageNode? {
        let counts = node.children.map { visibleCount($0, nil) }.filter { $0 > 0 }
        let list = listRoles.contains(node.role)
            || (runs && counts.count >= listItemsAtLeast && counts.filter { $0 < threadBefore }.count * 2 > counts.count)
        guard list || counts.count == 1 else { return node }
        guard let index = latest(in: node, count: { visibleCount($0, nil) }) else { return list ? nil : node }
        // Through a wrapper of one child (a chat's scroller) the run is still the climb's choice; a list's item isn't.
        guard let message = latestOnly(node.children[index], runs: runs && !list) else { return nil }
        var node = node
        node.children[index] = message
        node.children.removeFirst(index)
        return node
    }

    /// The characters of `read`'s lines before its box (all of them where it has none).
    static func textBefore(_ read: (lines: [String], box: Range<Int>?)) -> Int {
        read.lines[..<(read.box?.lowerBound ?? read.lines.count)].reduce(0) { $0 + $1.count }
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
