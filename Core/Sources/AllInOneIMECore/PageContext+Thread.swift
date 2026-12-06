import Foundation

// MARK: - The thread a message box belongs to

/// With the caret in a message or reply box in a web page, the window in front (`FrontContext`) sends the thread the box
/// belongs to, not the whole visible page: an open email's messages, not the inbox's list beside it; a topic's posts, not
/// the site's navigation or other topics; a chat's messages, not the list of other conversations. Told from the tree
/// alone (roles, subroles, how much visible text each level adds), the same rule in every page and browser.
extension PageContext {
    /// The least visible text, in characters, before the box (outside its own form) that makes a level the box's thread:
    /// more than a reply form's labels and help ("To", "Markdown is supported"), about a message's.
    static let threadBefore = 200
    /// How much more visible text the levels above that one may hold, all told, and still be the thread's (a subject's
    /// heading, a list's frame): a quarter. A level that holds more holds other things too (an inbox beside the thread).
    static let threadGrowth = 1.25
    /// Another pane of the page, beside the thread: its navigation, banner, search, sidebar, footer or main landmark, a
    /// tab panel, a dialog.
    static let paneSubroles: Set = ["AXLandmarkNavigation", "AXLandmarkBanner", "AXLandmarkSearch", "AXLandmarkComplementary",
                                    "AXLandmarkContentInfo", "AXLandmarkMain", "AXTabPanel", "AXApplicationDialog",
                                    "AXApplicationAlertDialog"]
    static let dialogSubroles: Set = ["AXApplicationDialog", "AXApplicationAlertDialog"]
    /// The box's own form, whose text (labels, help) isn't the thread's: the nearest form or region landmark around it.
    static let formSubroles: Set = ["AXLandmarkForm", "AXLandmarkRegion"]
    static let tableRoles: Set = ["AXTable", "AXGrid"]

    /// The part of `page` that is the focused box's thread; nil where the focus is in no message box (nothing focused in
    /// the page, a one-line field, a search box) or no level is its thread: the whole visible page goes then, as before.
    ///
    /// The box is a multi-line field (Chromium and WebKit tell a text area and a content-editable an AXTextArea), not in a
    /// search landmark. Climbing from it, the thread is the nearest level with `threadBefore` characters of visible
    /// static text before the box, not counting its own form's (nor any field's: fields tell no static text); then the
    /// levels above while, all told, they add at most a quarter more visible text (`threadGrowth`) and hold nothing
    /// beside it: another pane (`paneSubroles`) or a table (the inbox). Never past a dialog, and never the web area (the
    /// page's, a frame's): a dialog with too little before the box is the thread itself (a compose window: never the page
    /// behind it); a box that comes to the web area, or to another pane beside its own, before a level is its thread has
    /// none (a document editor's caret, a box beside the page's panes).
    static func threadScope(in page: PageNode, viewport: CGRect?) -> PageNode? {
        guard let way = indexPath(to: { $0.focused && $0.isField }, in: page) else { return nil }
        var nodes = [page]  // the page down to the box
        for index in way { nodes.append(nodes[nodes.count - 1].children[index]) }
        guard let box = nodes.last, box.role == "AXTextArea", !box.isPassword, box.subrole != "AXSearchField",
              !nodes.contains(where: { $0.subrole == "AXLandmarkSearch" }) else { return nil }
        let form = nodes.dropLast().lastIndex { formSubroles.contains($0.subrole ?? "") }
        var before = 0, visible = 0, scope: (level: Int, visible: Int)?
        for level in stride(from: nodes.count - 2, through: 0, by: -1) {
            let node = nodes[level], at = way[level]
            guard node.role != "AXWebArea" else { break }
            let others = node.children.indices.filter { $0 != at }.map { node.children[$0] }
            visible += others.reduce(0) { $0 + visibleCount($1, viewport) }
            let dialog = dialogSubroles.contains(node.subrole ?? "")
            if let found = scope {
                guard !holds(others, viewport, { paneSubroles.contains($0.subrole ?? "") || tableRoles.contains($0.role) }),
                      Double(visible) <= Double(found.visible) * threadGrowth else { break }
                scope = (level, found.visible)
            } else {
                // A dialog is the thread whatever it holds; any other level beside another pane: no thread.
                guard dialog || !holds(others, viewport, { paneSubroles.contains($0.subrole ?? "") }) else { return nil }
                if form.map({ level < $0 }) ?? true {
                    before += node.children[..<at].reduce(0) { $0 + visibleCount($1, viewport) }
                }
                if before >= threadBefore || dialog { scope = (level, visible) }
            }
            if dialog { break }
        }
        return scope.map { nodes[$0.level] }
    }

    /// The thread's text (`threadScope`), read from its own start, at most `Limits.visible` characters, what's nearest the
    /// box kept (`nearBox`); nil: no thread.
    static func threadText(in page: PageNode, viewport: CGRect?) -> String? {
        guard let scope = threadScope(in: page, viewport: viewport) else { return nil }
        return nilIfEmpty(nearBox(render(scope, viewport: viewport, limit: .max), limit: Limits.visible))
    }

    /// At most `limit` characters of a thread's lines, those nearest the box kept: the box's line (marked ★, `line`),
    /// the lines before it back from it (the latest messages), then those after it, as room is left. Text with no box's
    /// line: its last lines.
    static func nearBox(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        let lines = text.components(separatedBy: "\n")
        guard let at = lines.lastIndex(where: { $0.hasPrefix("★ ") && $0.hasSuffix("← you are here") }) else {
            return ReplyContext.lastLines(text, limit: limit)
        }
        let box = clip(lines[at], limit)
        var kept = [box], total = box.count
        for line in lines[..<at].reversed() {
            guard total + line.count + 1 <= limit else {
                if kept.count == 1, limit - total > 1 { kept.insert(String(line.suffix(limit - total - 1)), at: 0) }
                break
            }
            kept.insert(line, at: 0)
            total += line.count + 1
        }
        for line in lines[(at + 1)...] {
            guard total + line.count + 1 <= limit else { break }
            kept.append(line)
            total += line.count + 1
        }
        return kept.joined(separator: "\n")
    }

    /// The indices of the children from `page` down to the first node (depth first) that `matches`.
    static func indexPath(to matches: (PageNode) -> Bool, in page: PageNode) -> [Int]? {
        if matches(page) { return [] }
        for (index, child) in page.children.enumerated() {
            if let below = indexPath(to: matches, in: child) { return [index] + below }
        }
        return nil
    }

    /// The characters of visible static text in `node` (as `render` reads it: nothing outside `viewport`, nothing in a
    /// control).
    static func visibleCount(_ node: PageNode, _ viewport: CGRect?) -> Int {
        if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return 0 }
        guard !node.isControl else { return 0 }
        if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count, count > 0 {
            return count
        }
        return node.children.reduce(0) { $0 + visibleCount($1, viewport) }
    }

    /// Whether any of `nodes`, or anything visible in them, `matches`.
    static func holds(_ nodes: [PageNode], _ viewport: CGRect?, _ matches: (PageNode) -> Bool) -> Bool {
        nodes.contains { node in
            if let viewport, let frame = node.frame, frame.height <= 1 || !frame.intersects(viewport) { return false }
            return matches(node) || holds(node.children, viewport, matches)
        }
    }
}
