import Foundation

// MARK: - The thread a message box belongs to

/// With the caret in a message or reply box in a web page, every command that takes the page (the window in front,
/// `FrontContext`; `@reply`; `@agent`) takes the thread the box belongs to, or the box's own pane, never the whole
/// visible page: an open email's messages, not the inbox's list beside it; a topic's posts, not the site's navigation or
/// other topics; a chat's messages, not the list of other conversations; a new chat or a short mail with too little
/// before the box: its pane, never the panes beside it. Told from the tree alone (roles, subroles, how much visible text
/// each level adds), the same rule in every page and browser.
extension PageContext {
    /// The least visible text, in characters, before the box that makes a level the box's thread: more than a reply
    /// form's labels and help ("To", "Markdown is supported"), about a message's.
    static let threadBefore = 200
    /// How much more visible text the levels above that one may hold, all told, and still be the thread's (a list's
    /// frame): a quarter. A level that holds more holds other things too (an inbox beside the thread).
    static let threadGrowth = 1.25
    /// What a level above the thread may add whatever its share, so a short thread keeps its subject: headings, and
    /// `labelsAtMost` characters of other text (a date, a count), `headingsAtMost` in all. Not a list of names.
    static let labelsAtMost = 40
    static let headingsAtMost = 150
    /// Another pane of the page: its navigation, banner, search, sidebar, footer or main landmark, a tab panel, a dialog.
    static let paneSubroles: Set = ["AXLandmarkNavigation", "AXLandmarkBanner", "AXLandmarkSearch", "AXLandmarkComplementary",
                                    "AXLandmarkContentInfo", "AXLandmarkMain", "AXTabPanel", "AXApplicationDialog",
                                    "AXApplicationAlertDialog"]
    static let dialogSubroles: Set = ["AXApplicationDialog", "AXApplicationAlertDialog"]
    /// The box's own form, whose text (labels, help) alone never makes it, or a level inside it, the thread: the nearest
    /// form or region landmark around the box.
    static let formSubroles: Set = ["AXLandmarkForm", "AXLandmarkRegion"]
    static let tableRoles: Set = ["AXTable", "AXGrid"]

    /// The part of the page that goes with the caret in a message box: `node`, `level` hops below the page, `way` the
    /// indices from it down to the box; `thread`: it holds `threadBefore` characters before the box (messages), else it
    /// is the box's own pane (a new chat, a short mail, a compose window).
    struct Scope {
        var node: PageNode
        var level: Int
        var way: [Int]
        var thread: Bool
    }

    /// The level of `page` that goes in place of the visible page (`scope`); nil: the whole visible page goes.
    static func threadScope(in page: PageNode, viewport: CGRect?) -> PageNode? { scope(in: page, viewport: viewport)?.node }

    /// The part of `page` that goes with the caret in a message box; nil where the focus is in no message box (nothing
    /// focused in the page, a one-line field, a search box) or the box's page (a frame's, the page's) has no pane at all:
    /// the whole visible page goes then, as before.
    ///
    /// The box is a multi-line field (Chromium and WebKit tell a text area and a content-editable an AXTextArea), not in a
    /// search landmark. Climbing from it, at each level, what lies beside the box's branch (the level's other children):
    /// - A pane (`isPane`: a landmark of `paneSubroles` anywhere in it, or a table beside the branch) makes the level the
    ///   first boundary. The level itself goes when its own children before the box hold `threadBefore` characters (the
    ///   messages beside a "Details" pane), its panes left out; else the box's own pane goes: the level below it. A
    ///   pane is never climbed past, the web area (the page's, a frame's) never taken.
    /// - A dialog is taken whatever it holds (a compose window: never the page behind it).
    /// - The thread is the nearest level with `threadBefore` characters of visible text before the box (panes not
    ///   counted), adding some of its own, above the box's own form (`formSubroles`: its help text alone makes no
    ///   thread); then the levels above it while they add at most a quarter more (`threadGrowth`) or only headings and
    ///   short labels (`labelsOnly`), and no pane.
    /// - The web area with no pane beside the box's branch and no thread below it: none (a page of no panes, a document
    ///   editor's caret in a frame of its own).
    static func scope(in page: PageNode, viewport: CGRect?) -> Scope? {
        guard let way = indexPath(to: { $0.focused && $0.isField }, in: page) else { return nil }
        var nodes = [page]  // the page down to the box
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        guard let box = nodes.last, box.role == "AXTextArea", !box.isPassword, box.subrole != "AXSearchField",
              !nodes.contains(where: { $0.subrole == "AXLandmarkSearch" }) else { return nil }
        let form = nodes.dropLast().lastIndex { formSubroles.contains($0.subrole ?? "") } ?? nodes.count
        func scope(_ level: Int, thread: Bool) -> Scope {
            Scope(node: nodes[level], level: level, way: Array(way[level...]), thread: thread)
        }
        var before = 0, visible = 0, found: (level: Int, visible: Int)?
        for level in stride(from: nodes.count - 2, through: 0, by: -1) {
            let node = nodes[level], at = way[level]
            let others = node.children.indices.filter { $0 != at }.map { node.children[$0] }
            let beside = others.contains { isPane($0, viewport) }, web = node.role == "AXWebArea"
            let dialog = dialogSubroles.contains(node.subrole ?? "")
            let counts = node.children.indices.map { $0 == at ? 0 : besideCount(node.children[$0], viewport) }
            let own = counts[..<at].reduce(0, +)
            visible += counts.reduce(0, +)
            if let thread = found {
                guard !web, !beside, Double(visible) <= Double(thread.visible) * threadGrowth || labelsOnly(others, viewport)
                else { break }
                found = (level, thread.visible)
                if dialog { break }
                continue
            }
            let below = before
            before += own
            if dialog { return scope(level, thread: before >= threadBefore) }
            if beside {
                return !web && own >= threadBefore ? scope(level, thread: true) : scope(level + 1, thread: below >= threadBefore)
            }
            if web { return nil }
            if before >= threadBefore, level < form, own > 0 { found = (level, visible) }
        }
        return found.map { scope($0.level, thread: true) }
    }

    /// The scope's text (`scope`), read from its own start with the panes beside the box's branch left out, at most
    /// `Limits.visible` characters, what's nearest the box kept (`nearBox`), and where the box is in it.
    static func threadText(_ scope: Scope, viewport: CGRect?) -> (text: String, box: Range<Int>)? {
        let read = reading(scope.node, viewport: viewport, limit: .max, field: scope.way)
        // A piece of text with line breaks of its own is as many lines of the text.
        let split = read.lines.map { $0.components(separatedBy: "\n") }
        func line(_ index: Int) -> Int { split[..<index].reduce(0) { $0 + $1.count } }
        let lines = split.flatMap { $0 }
        let kept = nearBox(lines, box: read.box.map { line($0.lowerBound)..<line($0.upperBound) } ?? lines.count..<lines.count,
                           limit: Limits.visible)
        let text = kept.lines.joined(separator: "\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (text, kept.box)
    }

    /// At most `limit` characters of a thread's `lines`, those nearest the box kept: the box's own line (`box`; empty
    /// where the box is out of view: the place it would be), the lines before it back from it (the latest messages), then
    /// those after it, as room is left; and where the box is among those kept. The box is told by its place, never by
    /// its text: page text can look like its line.
    static func nearBox(_ lines: [String], box: Range<Int>, limit: Int) -> (lines: [String], box: Range<Int>) {
        let box = box.clamped(to: 0..<lines.count)
        guard lines.joined(separator: "\n").count > limit else { return (lines, box) }
        var kept = Array(lines[box]), total = kept.joined(separator: "\n").count
        if total > limit {
            kept = [clip(kept.joined(separator: " "), limit)]
            total = kept[0].count
        }
        let own = kept.count
        var start = 0  // the lines kept before the box
        for line in lines[..<box.lowerBound].reversed() {
            let room = limit - total - (kept.isEmpty ? 0 : 1)
            guard line.count <= room else {
                if start == 0, room > 0 {  // the end of the one line before it
                    kept.insert(String(line.suffix(room)), at: 0)
                    (start, total) = (1, limit)
                }
                break
            }
            total += line.count + (kept.isEmpty ? 0 : 1)
            kept.insert(line, at: 0)
            start += 1
        }
        for line in lines[box.upperBound...] {
            guard total + line.count + (kept.isEmpty ? 0 : 1) <= limit else { break }
            total += line.count + (kept.isEmpty ? 0 : 1)
            kept.append(line)
        }
        return (kept, start..<start + own)
    }

    /// The indices of the children from `page` down to the first node (depth first) that `matches`.
    static func indexPath(to matches: (PageNode) -> Bool, in page: PageNode) -> [Int]? {
        if matches(page) { return [] }
        for (index, child) in page.children.enumerated() {
            if let below = indexPath(to: matches, in: child) { return [index] + below }
        }
        return nil
    }

    // MARK: What lies beside the box's branch

    /// Whether `node`, beside the box's branch, is another pane: it holds a landmark of `paneSubroles` (visibly), or it
    /// is a table (`isTable`).
    static func isPane(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        holds([node], viewport) { paneSubroles.contains($0.subrole ?? "") } || isTable(node, viewport)
    }

    /// Whether `node`, beside the box's branch, is a table pane (an inbox's list): a visible table or grid, or nothing but
    /// one (wrappers whose visible text is all in it). A table sharing its node with other visible text (a message's
    /// sender line, its body around a layout table) is that message's: it neither ends the climb nor is left out.
    static func isTable(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return false }
        if tableRoles.contains(node.role) { return true }
        let shown = node.children.filter { visibleCount($0, viewport) > 0 }
        return shown.count == 1 && isTable(shown[0], viewport)
    }

    /// The characters of visible static text in `node`, beside the box's branch, that may be the thread's: none of a
    /// table pane's (`isTable`) nor of a pane landmark's in it.
    static func besideCount(_ node: PageNode, _ viewport: CGRect?) -> Int {
        isTable(node, viewport) ? 0 : visibleCount(node, viewport, panes: false)
    }

    /// The characters of visible static text in `node` (as `render` reads it: nothing outside `viewport`, nothing in a
    /// control; with `panes` false, nothing in a landmark of `paneSubroles`).
    static func visibleCount(_ node: PageNode, _ viewport: CGRect?, panes: Bool = true) -> Int {
        if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return 0 }
        guard !node.isControl, panes || !paneSubroles.contains(node.subrole ?? "") else { return 0 }
        if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count, count > 0 {
            return count
        }
        return node.children.reduce(0) { $0 + visibleCount($1, viewport, panes: panes) }
    }

    /// Whether the visible text of `nodes` is only headings and a short label or two (`labelsAtMost`, `headingsAtMost`):
    /// a subject, a date, a count, which a level above the thread may add whatever the thread's length.
    static func labelsOnly(_ nodes: [PageNode], _ viewport: CGRect?) -> Bool {
        var headings = 0, labels = 0
        func count(_ node: PageNode, heading: Bool) {
            if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return }
            guard !node.isControl else { return }
            if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count {
                if heading { headings += count } else { labels += count }
                return
            }
            node.children.forEach { count($0, heading: heading || node.role == "AXHeading") }
        }
        nodes.forEach { count($0, heading: false) }
        return labels <= labelsAtMost && headings + labels <= headingsAtMost
    }

    /// Whether any of `nodes`, or anything visible in them, `matches`.
    static func holds(_ nodes: [PageNode], _ viewport: CGRect?, _ matches: (PageNode) -> Bool) -> Bool {
        nodes.contains { node in
            if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return false }
            return matches(node) || holds(node.children, viewport, matches)
        }
    }
}
