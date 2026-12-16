import Foundation

// MARK: - The thread a message box belongs to

/// With the caret in a message or reply box in a web page, every command that takes the page (the window in front,
/// `FrontContext`; `@reply`; `@agent`) takes the thread the box belongs to, or the box's own pane, never the whole
/// visible page: an open email's messages, not the inbox's list beside it; a topic's posts, not the site's navigation or
/// other topics; a chat's messages, not the list of other conversations; a new chat or a short mail with too little
/// before the box: its pane, never the panes or the lists of other things beside it; a reply composer after the page's
/// main landmark (a drawer): main's posts; a box in a dialog: the dialog; a box in a frame: at most its frame. Told from
/// the tree alone (roles, subroles, how much visible text each level adds), the same rule in every page and browser.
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
    static let tableRoles: Set = ["AXTable", "AXGrid"]

    /// The part of the page that goes with the caret in a message box: `node`, `level` hops below the page, `way` the
    /// indices from it down to the box; `thread`: it holds `threadBefore` characters before the box (messages), else it
    /// is the box's own pane (a new chat, a short mail, a compose window). `main`: the page's main landmark before it,
    /// whose text is the thread `node` (a reply composer in a drawer) answers, read before it.
    struct Scope {
        var node: PageNode
        var level: Int
        var way: [Int]
        var thread: Bool
        var main: PageNode?
    }

    /// The level of `page` that goes in place of the visible page (`scope`); nil: the whole visible page goes.
    static func threadScope(in page: PageNode, viewport: CGRect?) -> PageNode? { scope(in: page, viewport: viewport)?.node }

    /// The part of `page` that goes with the caret in a message box; nil where the focus is in no message box (nothing
    /// focused in the page, a one-line field, a search box) or the page has no pane at all and no thread before the box:
    /// the whole visible page goes then, as before.
    ///
    /// The box is a multi-line field (Chromium and WebKit tell a text area and a content-editable an AXTextArea), not in a
    /// search landmark. A dialog around it (in its own document) is taken whatever it holds (`Climb.dialog`). Else,
    /// climbing from it, at each level, what lies beside the box's branch (the level's other children, before it and
    /// after it):
    /// - A pane (`Climb.isBoundary`: a landmark pane or a table pane, in view or not, or above the box's own form a
    ///   navigation list, but for the list right before the composer, `composerThread`) makes the level the first
    ///   boundary (`Climb.boundary`): a reply composer beside the page's main landmark (looked for inside the wrappers
    ///   beside the branch, never inside another landmark) takes main's text (`mainThread`); the level goes when its own children before the box hold `threadBefore` characters (the
    ///   messages beside a "Details" pane; the page's article beside its banner and footer), its panes left out; else
    ///   the box's own pane goes, the level below. A pane is never climbed past.
    /// - A frame's web area with no pane and no thread below it: the frame (a comment widget, an editor in a frame of
    ///   its own); the page's: none (a page of no panes, no lists and too little before the box: the visible page). A
    ///   frame 1 pixel high or wide (a text-event frame) is no frame.
    /// - Above the box's own form (`ownForm`: its help text alone makes no thread), the thread first: the nearest level
    ///   with `threadBefore` characters of visible text before the box (panes not counted) adding some of its own (a list
    ///   of messages beside a reply bar is the thread; so is a list right before the composer, whatever its role, but for
    ///   bare links: `composerThread`). Then a list of other things before a short branch with text of its own beyond a
    ///   label, summed over the branch's levels (`listBeside`: a new chat's heading beside a few chats' names), makes the
    ///   branch the box's own pane.
    /// - Above the thread: the levels while they add at most a quarter more than the thread's own text (`threadGrowth`)
    ///   or only headings and short labels (`labelsOnly`), or, right above it, the thread's earlier messages
    ///   (`earlierMessages`: a reply box in the last message's container), and no pane and no list of other things
    ///   (`isListPane`) is beside them.
    static func scope(in page: PageNode, viewport: CGRect?) -> Scope? {
        guard let way = indexPath(to: { $0.focused && $0.isField }, in: page) else { return nil }
        var nodes = [page]  // the page down to the box
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        guard let box = nodes.last, box.role == "AXTextArea", !box.isPassword, box.subrole != "AXSearchField",
              !nodes.contains(where: { $0.subrole == "AXLandmarkSearch" }) else { return nil }
        return Climb(nodes: nodes, way: way, viewport: viewport).scope()
    }

    /// The climb from a message box up (`scope`): `nodes` the page down to the box, `way` the indices between them,
    /// `form` the box's own form (`ownForm`: its text, labels and help, alone never makes it or a level inside it the
    /// thread; `nodes.count`: none).
    struct Climb {
        let nodes: [PageNode]
        let way: [Int]
        let viewport: CGRect?
        let form: Int

        init(nodes: [PageNode], way: [Int], viewport: CGRect?) {
            (self.nodes, self.way, self.viewport) = (nodes, way, viewport)
            form = Self.ownForm(nodes, way, viewport)
        }

        /// The level of the box's own form: the outermost form landmark around the box (a region inside it, around a
        /// list of attachments and the box, is the form's), else the nearest region landmark holding no thread: no list
        /// and no table beside the box's branch inside it (a region around a conversation, or around a mail list and the
        /// open mail, holds more: its text counts, its lists are looked at). `nodes.count`: none.
        static func ownForm(_ nodes: [PageNode], _ way: [Int], _ viewport: CGRect?) -> Int {
            let levels = nodes.indices.dropLast()
            if let form = levels.first(where: { nodes[$0].subrole == "AXLandmarkForm" }) { return form }
            let region = levels.last { level in
                nodes[level].subrole == "AXLandmarkRegion" && !(level..<nodes.count - 1).contains { inner in
                    nodes[inner].children.indices.contains { index in
                        let child = nodes[inner].children[index]
                        return index != way[inner] && (isListPane(child, viewport) || isTable(child))
                    }
                }
            }
            return region ?? nodes.count
        }

        func scope() -> Scope? {
            if let dialog = dialog() { return scope(dialog, thread: textBefore(from: dialog) >= threadBefore) }
            // `shown`: the text the branch shows before the box outside its own form, panes left out (`isLoose`).
            var before = 0, shown = (headings: 0, labels: 0), visible = 0, found: (level: Int, visible: Int)?
            var above = -1  // the level right above the thread first found: the only one its earlier messages may be at
            for level in stride(from: nodes.count - 2, through: 0, by: -1) {
                let node = nodes[level], at = way[level]
                // While no thread is found, the list right before the composer is none of the panes beside the branch.
                let list = found == nil ? composerThread(in: node, way: way[level...], viewport) : nil
                let others = node.children.indices.filter { $0 != at && $0 != list }.map { node.children[$0] }
                let beside = others.contains { isBoundary($0, level) }, web = isFrame(level)
                let counts = counts(level, list: list)
                let own = counts[..<at].reduce(0, +)
                visible += counts.reduce(0, +)
                if let thread = found {
                    guard !web, !beside, !others.contains(where: { isListPane($0, viewport) }) else { break }
                    // The quarter is the thread's own text's, its earlier messages taken or not: never compounding.
                    guard Double(visible) <= Double(thread.visible) * threadGrowth || labelsOnly(others, viewport)
                          || (level == above && earlierMessages(level, counts: counts)) else { break }
                    found = (level, thread.visible)
                    continue
                }
                let below = before
                before += own
                if beside { return boundary(level, own: own, below: below) }
                if web { return level > 0 ? scope(level, thread: before >= threadBefore) : nil }  // a frame's: the frame
                guard level < form else { continue }
                if before >= threadBefore, own > 0 { (found, above) = ((level, visible), level - 1); continue }  // the thread first
                if isLoose(shown), listBeside(level) { return scope(level + 1, thread: false) }
                let labels = labelCounts(node.children[..<at].filter { !isPane($0, viewport) }, viewport)
                shown = (shown.headings + labels.headings, shown.labels + labels.labels)
            }
            return found.map { scope($0.level, thread: true) }
        }

        func scope(_ level: Int, thread: Bool, main: PageNode? = nil) -> Scope {
            Scope(node: nodes[level], level: level, way: Array(way[level...]), thread: thread, main: main)
        }

        /// The level of the nearest dialog around the box in its own document (no frame between them): taken whatever it
        /// holds (a compose window, a reply window quoting the original), the panes beside the box's branch left out at
        /// every level, never narrowed below it by a pane or a list, never climbed past (the page behind it).
        func dialog() -> Int? {
            for level in stride(from: nodes.count - 2, through: 0, by: -1) {
                if dialogSubroles.contains(nodes[level].subrole ?? "") { return level }
                if isFrame(level) { return nil }
            }
            return nil
        }

        /// The characters of visible text before the box from `level` down, panes not counted.
        func textBefore(from level: Int) -> Int {
            (level..<nodes.count - 1).reduce(0) { total, inner in
                let list = composerThread(in: nodes[inner], way: way[inner...], viewport)
                return total + counts(inner, list: list)[..<way[inner]].reduce(0, +)
            }
        }

        /// The characters of visible text in each child of the node at `level` that may be the thread's: none of the box's
        /// branch, none of a pane's (`besideCount`) but `list`'s (`composerThread`: never a pane).
        func counts(_ level: Int, list: Int?) -> [Int] {
            nodes[level].children.indices.map { index in
                let child = nodes[level].children[index]
                if index == way[level] { return 0 }
                return index == list ? visibleCount(child, viewport) : besideCount(child, viewport)
            }
        }

        /// Whether the node at `level` is a document: the page's web area, or a frame's more than 1 pixel high and wide (a
        /// document editor's text-event frame is no frame: the climb goes on as though it weren't there).
        func isFrame(_ level: Int) -> Bool {
            guard nodes[level].role == "AXWebArea" else { return false }
            guard level > 0, let frame = nodes[level].frame else { return true }
            return frame.height > 1 && frame.width > 1
        }

        /// Whether `node`, beside the box's branch at `level`, is a pane that makes the level a boundary: a landmark pane
        /// or a table pane, or, above the box's own form, a navigation list (a list of links inside the form is the
        /// composer's, left out of the read as any pane but no boundary).
        func isBoundary(_ node: PageNode, _ level: Int) -> Bool {
            isLandmarkPane(node) || isTable(node) || (level < form && isNavigationList(node, viewport))
        }

        /// The scope at the first level with a pane beside the box's branch: with the branch a reply composer beside the
        /// page's main landmark, main's thread (`mainThread`); the level itself, its panes left out, when its own children
        /// before the branch hold `threadBefore` characters (`own`; the web area too: an article straight in the page);
        /// else the box's own pane, the level below (a thread when the branch holds `threadBefore` before the box).
        func boundary(_ level: Int, own: Int, below: Int) -> Scope {
            if own < threadBefore, let main = mainThread(level) { return scope(level + 1, thread: true, main: main) }
            return own >= threadBefore ? scope(level, thread: true) : scope(level + 1, thread: below >= threadBefore)
        }

        /// An inline reply can make the last message look like the whole thread. Take the level right above it only
        /// with an earlier expanded message whose header matches its own. Repeated rows alone could be an inbox.
        /// A collapsed message shows just the row (sender, snippet, date). Allow short dividers between messages,
        /// with one allowance for the whole level so a strip of names can't pass as dates.
        func earlierMessages(_ level: Int, counts: [Int]) -> Bool {
            let node = nodes[level], at = way[level], branch = nodes[level + 1]
            guard !counts[(at + 1)...].contains(where: { $0 > 0 }),
                  let header = messageHeader(branch.children[..<way[level + 1]]) else { return false }
            var expanded = false, labels = 0
            for index in 0..<at where counts[index] > 0 {
                let child = node.children[index]
                if child.role == branch.role {
                    if messageHeader(child.children[...]) == header { expanded = true; continue }
                    if messageRow(child) == header { continue }
                }
                labels += counts[index]
                if labels > labelsAtMost { return false }
            }
            return expanded
        }

        /// An expanded message starts with a row of fields and has text below it. Only compare the row: the body
        /// can contain its own headings, links, layout tables and attachments.
        func messageHeader(_ children: ArraySlice<PageNode>) -> [String]? {
            let shown = children.filter { visibleCount($0, viewport) > 0 }
            guard shown.count > 1, let first = shown.first else { return nil }
            return messageRow(first)
        }

        /// The roles of a row and its visible fields. Where frames are known the fields must share a line: a card's
        /// name, bio and stats one below the other can have exactly the same roles.
        func messageRow(_ node: PageNode) -> [String]? {
            let fields = node.children.filter { visibleCount($0, viewport) > 0 }
            guard fields.count > 1, !holdsHeading(node, viewport) else { return nil }
            let frames = fields.compactMap(\.frame)
            if let top = frames.map(\.minY).max(), let bottom = frames.map(\.maxY).min(), top >= bottom { return nil }
            return [node.role] + fields.map(\.role)
        }

        /// Whether a list of other things (`isListPane`, no pane: a plain list, not navigation) before the box's branch at
        /// `level` makes the branch the box's own pane, the branch holding text of its own beyond a label (`isLoose`,
        /// checked by the caller) and under `threadBefore` characters with the list (a list holding more is the thread,
        /// taken first): a few chats' names beside a new chat's heading. Never beside a bare composer or one with only a
        /// reply bar or a hint: a list there is its messages.
        func listBeside(_ level: Int) -> Bool {
            nodes[level].children[..<way[level]].contains { !isPane($0, viewport) && isListPane($0, viewport) }
        }

        /// Whether the branch shows text before the box beyond a label (`shown`: its levels' children before the box's
        /// branch, panes left out, summed over the levels): a heading, or more than `labelsAtMost` characters in all (a
        /// message, two short lines on two levels), never only a reply bar's "Replying to Ann" or a hint.
        func isLoose(_ shown: (headings: Int, labels: Int)) -> Bool {
            shown.headings > 0 || shown.labels > labelsAtMost
        }

        /// The page's main landmark beside the box's branch at `level` whose text is the box's thread: the only main
        /// landmark there, before the branch in reading order, holding `threadBefore` characters of its own (its panes and
        /// tables not counted, at any depth); the branch a reply composer: under `threadBefore` characters in all and no
        /// heading of its own (a composer in a drawer or a portal after main; never a chat widget with its own title).
        func mainThread(_ level: Int) -> PageNode? {
            let node = nodes[level], at = way[level], branch = nodes[level + 1]
            guard visibleCount(branch, viewport) < threadBefore, !holdsHeading(branch, viewport) else { return nil }
            let mains = node.children.indices.filter { $0 != at }.flatMap { index in
                landmarks(in: node.children[index], "AXLandmarkMain", viewport).map { (index: index, node: $0) }
            }
            guard mains.count == 1, let main = mains.first, main.index < at,
                  main.node.children.reduce(0, { $0 + (isPane($1, viewport) ? 0 : visibleCount($1, viewport, panes: false)) })
                    >= threadBefore else { return nil }
            return main.node
        }
    }

    /// The scope's text (`scope`), read from its own start with the panes beside the box's branch left out, at most
    /// `Limits.visible` characters, what's nearest the box kept (`nearBox`), and where the box is in it. With `main`
    /// before it, main's text first, its own panes and tables left out at any depth. Never a button's label or a bar of
    /// controls' text (`reading`'s `buttons`). With `whole` (the scope's node read again whole, off-screen too:
    /// `wholeRead`), its text in place of what was in view, and where the message the box answers starts in it (`start`:
    /// its start is kept with its end when it doesn't fit).
    static func threadText(_ scope: Scope, viewport: CGRect?, whole: PageNode? = nil) -> (text: String, box: Range<Int>, start: Int?)? {
        let shown = reading(scope.node, viewport: viewport, limit: .max, field: scope.way, buttons: false)
        // Whole, it holds what was in view and more; one that came out shorter before the box (read without the window,
        // a pane told differently) is left for what was in view.
        let wholeRead = whole.flatMap { wholeRead($0, as: scope) }.flatMap { textBefore($0.read) >= textBefore(shown) ? $0 : nil }
        var read = wholeRead?.read ?? shown
        var start = wholeRead?.start
        if let main = scope.main {
            // Read as the end of a way: its children that are panes left out, and every landmark and table below them.
            let lines = reading(main, viewport: viewport, limit: .max, field: [], panes: false, buttons: false).lines
            read = (lines + read.lines, read.box.map { $0.lowerBound + lines.count..<$0.upperBound + lines.count })
            start = start.map { $0 + lines.count }
        }
        // A piece of text with line breaks of its own is as many lines of the text.
        let split = read.lines.map { $0.components(separatedBy: "\n") }
        func line(_ index: Int) -> Int { split[..<index].reduce(0) { $0 + $1.count } }
        let lines = split.flatMap { $0 }
        let box = read.box.map { line($0.lowerBound)..<line($0.upperBound) } ?? lines.count..<lines.count
        let first = start.map(line)
        let kept = nearBox(lines, box: box, limit: Limits.visible, start: first)
        let text = kept.lines.joined(separator: "\n")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        // Where the message starts among the lines kept: their first line where its start was left out.
        return (text, kept.box, first.map { max(0, kept.box.lowerBound - (box.clamped(to: 0..<lines.count).lowerBound - $0)) })
    }

    /// At most `limit` characters of a thread's `lines`, those nearest the box kept: the box's own line (`box`; empty
    /// where the box is out of view: the place it would be), the lines before it back from it (the latest messages), then
    /// those after it, as room is left; and where the box is among those kept. The box is told by its place, never by
    /// its text: page text can look like its line. With `start` (the line where the message the box answers starts),
    /// a message that doesn't fit keeps its start too (`headAndEnd`).
    static func nearBox(_ lines: [String], box: Range<Int>, limit: Int, start: Int? = nil) -> (lines: [String], box: Range<Int>) {
        let box = box.clamped(to: 0..<lines.count)
        let near = nearest(lines, box: box, limit: limit)
        return headAndEnd(lines, box: box, limit: limit, start: start, near: near) ?? near
    }

    /// `nearBox` without a message's start: the box's lines, those before it back from it, then those after it.
    private static func nearest(_ lines: [String], box: Range<Int>, limit: Int) -> (lines: [String], box: Range<Int>) {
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
