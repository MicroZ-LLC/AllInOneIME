import Foundation

// MARK: - What lies beside a message box's branch

/// What the climb from a message box (`PageContext.scope`) tells from what lies beside the box's branch: another pane
/// (a landmark pane, a table pane, a navigation list), a list of other things (chats, folders), the page's main landmark;
/// and what of it counts toward a thread. Told from the tree alone (roles, subroles, visible text), the same rule in
/// every page.
extension PageContext {
    /// A list of other things by its items (`holdsItems`): at least this many, each under `listItemAtMost` characters.
    static let listItemsAtLeast = 5
    static let listItemAtMost = 100
    /// A list by its role (`isListPane`); a table or a grid is a pane of its own already (`isTable`).
    static let listRoles: Set = ["AXList", "AXOutline"]
    /// What a list of other things' items mostly are (`holdsItems`): links, rows or cells. A button's label is no item's
    /// text: a bar of buttons (a composer's formatting bar) is no list.
    static let itemRoles: Set = ["AXLink", "AXRow", "AXCell"]
    /// Bars of controls (a formatting toolbar, a tab bar, a menu bar): controls, never text, a pane or a list.
    static let controlBarRoles: Set = ["AXToolbar", "AXTabGroup", "AXMenuBar"]

    /// Whether `node`, beside the box's branch, is another pane: a landmark pane (`isLandmarkPane`), a table pane
    /// (`isTable`) or a navigation list (`isNavigationList`). The read of a thread leaves such a node out (`reading`).
    static func isPane(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        isLandmarkPane(node, viewport) || isTable(node, viewport) || isNavigationList(node, viewport)
    }

    /// Whether `node` is a landmark of `paneSubroles`, or nothing but such landmarks: wrappers whose visible content
    /// (text, controls) is all in them, but for a short label or heading (`labelsOnly`: a site's name beside its
    /// navigation). A node holding other visible text besides a landmark is content: an earlier HTML mail's header,
    /// navigation and footer are its message's, as a layout table is (`isTable`).
    static func isLandmarkPane(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        guard onScreen(node, viewport) else { return false }
        if paneSubroles.contains(node.subrole ?? "") { return true }
        var panes = 0, rest: [PageNode] = []
        for child in node.children where onScreen(child, viewport) && shownCount(child, viewport) > 0 {
            if isLandmarkPane(child, viewport) { panes += 1 } else { rest.append(child) }
        }
        return panes > 0 && labelsOnly(rest, viewport)
    }

    /// Whether `node`, beside the box's branch, is a table pane (an inbox's list): a visible table or grid, or nothing but
    /// one (wrappers whose visible text is all in it). A table sharing its node with other visible text (a message's
    /// sender line, its body around a layout table) is that message's: it neither ends the climb nor is left out.
    static func isTable(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        isOrOnlyWraps(node, viewport) { tableRoles.contains($0.role) }
    }

    /// Whether `node`, beside the box's branch, is a list of other things: it shows text (a bar of controls never is),
    /// and it is, or only wraps, a list or an outline (`listRoles`), or it holds short items that hold most of its text
    /// (`holdsItems`: rows of links).
    static func isListPane(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        guard visibleCount(node, viewport) > 0 else { return false }
        return isOrOnlyWraps(node, viewport) { listRoles.contains($0.role) } || holdsItems(node, viewport)
    }

    /// Whether `node` is a list of other things that is navigation (`isListPane`, `isNavigation`): other chats, folders,
    /// other mails by their links. A pane: never a thread's, left out of it wherever it is beside the box's branch.
    static func isNavigationList(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        isListPane(node, viewport) && isNavigation(node, viewport)
    }

    /// Whether `node` holds a run of items (a node's children with visible text, at any depth in it): `listItemsAtLeast`
    /// or more, each under `listItemAtMost` characters, more than half of them links, rows or cells (`itemRoles`, or
    /// nothing but one), holding at least half of `node`'s visible text: a folder list's rows, chats as links. A message
    /// with a few links in its text holds no such run. Only static text counts (a link's words), never a button's label.
    static func holdsItems(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        let total = visibleCount(node, viewport)
        func run(_ list: PageNode) -> Bool {
            guard onScreen(list, viewport) else { return false }
            let counts = list.children.map { visibleCount($0, viewport) }
            let items = list.children.indices.filter { counts[$0] > 0 }
            if items.count >= listItemsAtLeast, items.allSatisfy({ counts[$0] < listItemAtMost }),
               items.filter({ isItem(list.children[$0], viewport, itemRoles) }).count * 2 > items.count,
               items.reduce(0, { $0 + counts[$1] }) * 2 >= total { return true }
            return list.children.contains(where: run)
        }
        return total > 0 && run(node)
    }

    /// Whether the list `node` is navigation, never a chat's messages: its text, but for a heading or a label
    /// (`labelsAtMost` characters), is a tree (an outline) or a list whose items are, more than half of them, links
    /// (`isNavigationItem`): other chats, folders or mails by name. A message's author button and time link beside its
    /// text don't make it one.
    static func isNavigation(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        let total = visibleCount(node, viewport)
        func list(_ candidate: PageNode) -> Bool {
            let text = visibleCount(candidate, viewport)
            guard text > 0, total - text <= labelsAtMost else { return false }
            if candidate.role == "AXOutline" { return true }
            let items = candidate.children.filter { visibleCount($0, viewport) > 0 }
            if items.count >= 2, items.filter({ isNavigationItem($0, viewport) }).count * 2 > items.count { return true }
            return candidate.children.contains(where: list)
        }
        return list(node)
    }

    /// Whether a list's item is a link to another thing: its links hold more than half its text, the rest at most a
    /// label (`labelsAtMost`: a time, a count, a sender beside a mail's subject).
    static func isNavigationItem(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        let text = visibleCount(node, viewport), links = linkCount(node, viewport)
        return links * 2 > text && text - links <= labelsAtMost
    }

    /// Whether `node` is of `roles`, or nothing but one (wrappers with one child showing text).
    static func isItem(_ node: PageNode, _ viewport: CGRect?, _ roles: Set<String>) -> Bool {
        guard onScreen(node, viewport) else { return false }
        if roles.contains(node.role) { return true }
        let shown = node.children.filter { visibleCount($0, viewport) > 0 }
        return shown.count == 1 && isItem(shown[0], viewport, roles)
    }

    /// Whether `node` matches, or is nothing but a node that does: wrappers whose visible text is all in one child.
    static func isOrOnlyWraps(_ node: PageNode, _ viewport: CGRect?, _ matches: (PageNode) -> Bool) -> Bool {
        guard onScreen(node, viewport) else { return false }
        if matches(node) { return true }
        let shown = node.children.filter { visibleCount($0, viewport) > 0 }
        return shown.count == 1 && isOrOnlyWraps(shown[0], viewport, matches)
    }

    /// The landmarks of `subrole` on screen in `node` (it included), not looking inside one.
    static func landmarks(in node: PageNode, _ subrole: String, _ viewport: CGRect?) -> [PageNode] {
        guard onScreen(node, viewport) else { return [] }
        return node.subrole == subrole ? [node] : node.children.flatMap { landmarks(in: $0, subrole, viewport) }
    }

    /// Whether `node` shows a heading of its own (on screen): a pane's title, never a reply composer's.
    static func holdsHeading(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        guard onScreen(node, viewport) else { return false }
        return node.role == "AXHeading" || node.children.contains { holdsHeading($0, viewport) }
    }

    // MARK: How much text

    /// The characters of visible static text in `node`, beside the box's branch, that may be the thread's: none of a
    /// pane's (`isPane`), all of content's (a landmark inside a message is the message's).
    static func besideCount(_ node: PageNode, _ viewport: CGRect?) -> Int {
        isPane(node, viewport) ? 0 : visibleCount(node, viewport)
    }

    /// The characters of visible static text in `node` (as `render` reads it: nothing outside `viewport`, nothing in a
    /// control or a bar of controls; with `panes` false, nothing in a landmark of `paneSubroles` or a table, at any depth).
    static func visibleCount(_ node: PageNode, _ viewport: CGRect?, panes: Bool = true) -> Int {
        guard onScreen(node, viewport), !node.isControl, !controlBarRoles.contains(node.role),
              panes || !(paneSubroles.contains(node.subrole ?? "") || tableRoles.contains(node.role)) else { return 0 }
        if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count, count > 0 {
            return count
        }
        return node.children.reduce(0) { $0 + visibleCount($1, viewport, panes: panes) }
    }

    /// The characters of visible static text in `node`'s links.
    static func linkCount(_ node: PageNode, _ viewport: CGRect?) -> Int {
        node.role == "AXLink" ? visibleCount(node, viewport) : node.children.reduce(0) { $0 + linkCount($1, viewport) }
    }

    /// What `node` shows, in characters: its visible static text, a control's label counted (a button's words). What
    /// makes a wrapper's child content (`isLandmarkPane`).
    static func shownCount(_ node: PageNode, _ viewport: CGRect?) -> Int {
        guard onScreen(node, viewport) else { return 0 }
        if node.isControl { return node.label?.count ?? 0 }
        if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count, count > 0 {
            return count
        }
        return node.children.reduce(0) { $0 + shownCount($1, viewport) }
    }

    /// The characters of visible text of `nodes` in headings, and in other text (labels), as `labelsOnly` counts them.
    static func labelCounts(_ nodes: some Sequence<PageNode>, _ viewport: CGRect?) -> (headings: Int, labels: Int) {
        var headings = 0, labels = 0
        func count(_ node: PageNode, heading: Bool) {
            guard onScreen(node, viewport), !node.isControl else { return }
            if node.role == "AXStaticText", let count = node.value?.trimmingCharacters(in: .whitespacesAndNewlines).count {
                if heading { headings += count } else { labels += count }
                return
            }
            node.children.forEach { count($0, heading: heading || node.role == "AXHeading") }
        }
        nodes.forEach { count($0, heading: false) }
        return (headings, labels)
    }

    /// Whether the visible text of `nodes` is only headings and a short label or two (`labelsAtMost`, `headingsAtMost`):
    /// a subject, a date, a count, which a level above the thread may add whatever the thread's length.
    static func labelsOnly(_ nodes: [PageNode], _ viewport: CGRect?) -> Bool {
        let counts = labelCounts(nodes, viewport)
        return counts.labels <= labelsAtMost && counts.headings + counts.labels <= headingsAtMost
    }

    /// Whether `node` is on the screen: inside `viewport` (nil: everything is), not pinned to its edge with a height of
    /// 1 or less (Chrome's way with what is scrolled out of view); a node with no frame is.
    static func onScreen(_ node: PageNode, _ viewport: CGRect?) -> Bool {
        guard let viewport, let frame = node.frame else { return true }
        return frame.height > 1 && frame.intersects(viewport)
    }
}
