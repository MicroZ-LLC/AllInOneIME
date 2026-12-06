import Foundation

// MARK: - The thread a message box belongs to

/// With the caret in a message or reply box in a web page, every command that takes the page (the window in front,
/// `FrontContext`; `@reply`; `@agent`) takes the thread the box belongs to, or the box's own pane, never the whole
/// visible page: an open email's messages, not the inbox's list beside it; a topic's posts, not the site's navigation or
/// other topics; a chat's messages, not the list of other conversations; a new chat or a short mail with too little
/// before the box: its pane, never the panes or the lists of other things beside it; a composer outside the page's main
/// landmark: main's posts; a box in a frame: at most its frame. Told from the tree alone (roles, subroles, how much
/// visible text each level adds), the same rule in every page and browser.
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
    /// is the box's own pane (a new chat, a short mail, a compose window). `main`: the page's main landmark beside it,
    /// whose text is the thread `node` (a composer in a drawer) belongs to, read before it (`first`) or after it.
    struct Scope {
        var node: PageNode
        var level: Int
        var way: [Int]
        var thread: Bool
        var main: (node: PageNode, first: Bool)?
    }

    /// The level of `page` that goes in place of the visible page (`scope`); nil: the whole visible page goes.
    static func threadScope(in page: PageNode, viewport: CGRect?) -> PageNode? { scope(in: page, viewport: viewport)?.node }

    /// The part of `page` that goes with the caret in a message box; nil where the focus is in no message box (nothing
    /// focused in the page, a one-line field, a search box) or the page has no pane at all and no thread before the box:
    /// the whole visible page goes then, as before.
    ///
    /// The box is a multi-line field (Chromium and WebKit tell a text area and a content-editable an AXTextArea), not in a
    /// search landmark. Climbing from it, at each level, what lies beside the box's branch (the level's other children):
    /// - The page's main landmark beside a branch holding under `threadBefore` characters in all, the only main there
    ///   and holding `threadBefore` of its own (`mainThread`): main's text is the thread, with the branch (a composer in
    ///   a drawer or a portal outside main: the posts it answers).
    /// - A list of other things before a branch holding under `threadBefore` characters before the box (`listBeside`:
    ///   other chats, folders): the branch is the box's own pane, unless the lists are the box's own messages.
    /// - A dialog is taken whatever it holds (a compose window: never the page behind it).
    /// - A pane (`isPane`: a landmark pane or a table pane beside the branch) makes the level the first boundary. The
    ///   level itself goes when its own children before the box hold `threadBefore` characters (the messages beside a
    ///   "Details" pane), its panes left out; else the box's own pane goes: the level below it. A pane is never climbed
    ///   past, the web area (the page's, a frame's) never taken there.
    /// - A frame's web area with no pane and no thread below it: the frame (a comment widget, an editor in a frame of
    ///   its own); the page's: none (a page of no panes, no lists and too little before the box: the visible page).
    /// - The thread is the nearest level with `threadBefore` characters of visible text before the box (panes not
    ///   counted), adding some of its own, above the box's own form (`formSubroles`: its help text alone makes no
    ///   thread); then the levels above it while they add at most a quarter more (`threadGrowth`) or only headings and
    ///   short labels (`labelsOnly`), and no pane and no list of other things (`isListPane`) is beside them.
    static func scope(in page: PageNode, viewport: CGRect?) -> Scope? {
        guard let way = indexPath(to: { $0.focused && $0.isField }, in: page) else { return nil }
        var nodes = [page]  // the page down to the box
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        guard let box = nodes.last, box.role == "AXTextArea", !box.isPassword, box.subrole != "AXSearchField",
              !nodes.contains(where: { $0.subrole == "AXLandmarkSearch" }) else { return nil }
        let form = nodes.dropLast().lastIndex { formSubroles.contains($0.subrole ?? "") } ?? nodes.count
        return Climb(nodes: nodes, way: way, viewport: viewport, form: form).scope()
    }

    /// The climb from a message box up (`scope`): `nodes` the page down to the box, `way` the indices between them,
    /// `form` the box's own form (the nearest form or region landmark around it; `nodes.count`: none).
    struct Climb {
        let nodes: [PageNode]
        let way: [Int]
        let viewport: CGRect?
        let form: Int

        func scope() -> Scope? {
            // `loose`: the text before the box in the branch outside its own form (a heading, a message: not a label).
            var before = 0, loose = 0, visible = 0, found: (level: Int, visible: Int)?
            for level in stride(from: nodes.count - 2, through: 0, by: -1) {
                let node = nodes[level], at = way[level]
                let others = node.children.indices.filter { $0 != at }.map { node.children[$0] }
                let beside = others.contains { isPane($0, viewport) }, web = node.role == "AXWebArea"
                let dialog = dialogSubroles.contains(node.subrole ?? "")
                let counts = node.children.indices.map { $0 == at ? 0 : besideCount(node.children[$0], viewport) }
                let own = counts[..<at].reduce(0, +)
                visible += counts.reduce(0, +)
                if let thread = found {
                    guard !web, !beside, !others.contains(where: { isListPane($0, viewport) }),
                          Double(visible) <= Double(thread.visible) * threadGrowth || labelsOnly(others, viewport)
                    else { break }
                    found = (level, thread.visible)
                    if dialog { break }
                    continue
                }
                let below = before
                before += own
                if beside, let main = mainThread(level) { return scope(level + 1, thread: true, main: main) }
                if listBeside(level, below: below, loose: loose) { return scope(level + 1, thread: false) }
                if dialog { return scope(level, thread: before >= threadBefore) }
                if beside {
                    return !web && own >= threadBefore ? scope(level, thread: true) : scope(level + 1, thread: below >= threadBefore)
                }
                if web { return level > 0 ? scope(level, thread: before >= threadBefore) : nil }  // a frame's: the frame
                if level < form { loose += own }
                if before >= threadBefore, level < form, own > 0 { found = (level, visible) }
            }
            return found.map { scope($0.level, thread: true) }
        }

        func scope(_ level: Int, thread: Bool, main: (node: PageNode, first: Bool)? = nil) -> Scope {
            Scope(node: nodes[level], level: level, way: Array(way[level...]), thread: thread, main: main)
        }

        /// Whether a list of other things (`isListPane`, no pane already) before the box's branch at `level`, the branch
        /// holding under `threadBefore` characters before the box (`below`), makes the branch the box's own pane: a
        /// list of other chats beside a new chat, a folder list beside a short mail. Not where nothing of the branch
        /// before the box shows text but its own form's (`loose` 0: the box is a bare composer, its messages right
        /// above it, a chat's list or a mail's earlier messages), unless a list there is navigation (`isNavigation`: a
        /// tree, or items that are each nothing but a link or a button: names of other chats, never messages).
        func listBeside(_ level: Int, below: Int, loose: Int) -> Bool {
            guard below < threadBefore else { return false }
            let lists = nodes[level].children[..<way[level]].filter { !isPane($0, viewport) && isListPane($0, viewport) }
            guard !lists.isEmpty else { return false }
            return loose > 0 || lists.contains { isNavigation($0, viewport) }
        }

        /// The page's main landmark beside the box's branch at `level` whose text is the box's thread: the only main
        /// landmark there, holding `threadBefore` characters of its own (its panes and the tables beside its content
        /// not counted), the branch holding under `threadBefore` characters in all (a composer in a drawer or a portal
        /// outside main, the posts in it); `first`: it comes before the branch. Nil: none such.
        func mainThread(_ level: Int) -> (node: PageNode, first: Bool)? {
            let node = nodes[level], at = way[level]
            guard visibleCount(nodes[level + 1], viewport) < threadBefore else { return nil }
            let mains = node.children.indices.filter { $0 != at }.flatMap { index in
                landmarks(in: node.children[index], "AXLandmarkMain", viewport).map { (node: $0, first: index < at) }
            }
            guard mains.count == 1, let main = mains.first,
                  main.node.children.reduce(0, { $0 + (isTable($1, viewport) ? 0 : visibleCount($1, viewport, panes: false)) })
                    >= threadBefore else { return nil }
            return main
        }
    }

    /// The scope's text (`scope`), read from its own start with the panes beside the box's branch left out, at most
    /// `Limits.visible` characters, what's nearest the box kept (`nearBox`), and where the box is in it. With `main`
    /// beside it, main's text first (or after it), its own panes and the tables beside its content left out.
    static func threadText(_ scope: Scope, viewport: CGRect?) -> (text: String, box: Range<Int>)? {
        var read = reading(scope.node, viewport: viewport, limit: .max, field: scope.way)
        if let main = scope.main {
            // Read as the end of a way: its children that are panes or tables left out, and every landmark below them.
            let lines = reading(main.node, viewport: viewport, limit: .max, field: [], landmarks: true).lines
            read = main.first ? (lines + read.lines, read.box.map { $0.lowerBound + lines.count..<$0.upperBound + lines.count })
                : (read.lines + lines, read.box)
        }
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
}
