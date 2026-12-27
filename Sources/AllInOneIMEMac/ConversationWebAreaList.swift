import ApplicationServices
import CoreGraphics

extension ConversationWebArea {
    private struct Geometry {
        let area: CGRect, branch: CGRect, composer: CGRect

        var room: CGFloat { branch.minY - area.minY }

        func admits(_ frame: CGRect) -> Bool {
            !frame.isEmptyArea && 2 * frame.height >= room && frame.maxY <= branch.minY + 1 && frame.minX >= area.minX - 1
                && frame.maxX <= area.maxX + 1
                && frame.minX <= composer.midX && composer.midX <= frame.maxX && composer.maxY > frame.maxY
                && branch.minX <= composer.midX && composer.midX <= branch.maxX
        }
    }

    mutating func list(above composer: Tree.Element, chain: [Link]) -> List? {
        guard let composerFrame = tree.frame(of: composer), !composerFrame.isEmptyArea else { return stop(.framesUnknown) }
        var (branch, branchFrame) = (composer, composerFrame)
        var boxes: [CGRect] = []
        for link in chain {
            guard let area = framed(link.element) else { return nil }
            if branchFrame.minY - area.minY > branchFrame.height {
                guard let again = children(of: link.element) else { return nil }
                guard again.count == link.children.count, zip(again, link.children).allSatisfy({ tree.same($0, $1) }) else {
                    return stop(.changed)
                }
                guard let ownFrame = holdsTheBoxsButtons(again, besides: branch, branchFrame) else { return nil }
                if !ownFrame {
                    guard var list = listAmong(again, besides: branch, Geometry(area: area, branch: branchFrame, composer: composerFrame))
                    else {
                        return nil
                    }
                    guard boxes.allSatisfy({ list.frame.minX < $0.minX - 1 && list.frame.maxX > $0.maxX + 1 }) else { return stop(.noList) }
                    (list.parent, list.parentChildren) = (link.element, again)
                    return list
                }
            }
            if !boxes.isEmpty || somethingStands(above: branchFrame, in: area, among: link.children) { boxes.append(area) }
            (branch, branchFrame) = (link.element, area)
        }
        return stop(.noList)
    }

    private func somethingStands(above branch: CGRect, in area: CGRect, among kids: [Tree.Element]) -> Bool {
        guard branch.minY - area.minY >= Self.leastLine else { return false }
        return kids.contains { kid in
            tree.frame(of: kid).map { !$0.isEmptyArea && $0.height >= Self.leastLine && $0.maxY <= branch.minY + 1 } ?? true
        }
    }

    private static var leastLine: CGFloat { 14 }

    private mutating func holdsTheBoxsButtons(_ kids: [Tree.Element], besides branch: Tree.Element, _ branchFrame: CGRect) -> Bool? {
        for kid in kids where !tree.same(kid, branch) {
            guard let role = roleOf(kid) else { return nil }
            guard role == kAXButtonRole as String, let frame = tree.frame(of: kid), !frame.isEmptyArea else { continue }
            if frame.maxY > branchFrame.minY { return true }
        }
        return false
    }

    private mutating func listAmong(_ kids: [Tree.Element], besides branch: Tree.Element, _ geometry: Geometry) -> List? {
        var others: [(element: Tree.Element, frame: CGRect)] = []
        for kid in kids where !tree.same(kid, branch) {
            guard let frame = framed(kid) else { return nil }
            others.append((kid, frame))
        }
        var lists: [List] = []
        for other in others where geometry.admits(other.frame) {
            guard let list = collected(other.element, frame: other.frame) else { return nil }
            lists.append(list)
        }
        let withText = lists.filter { !$0.texts.isEmpty }
        if withText.count > 1 { return stop(.moreThanOneList) }
        guard var only = withText.first, lists.count == 1, anchored(only, among: kids, before: branch, geometry) else {
            return stop(.noList)
        }
        only.siblings = others.filter { !tree.same($0.element, only.root) } + [(branch, geometry.branch)]
        return only
    }

    public mutating func texts(of snapshot: ConversationListSnapshot<Tree.Element>) -> [Tree.Element]? {
        collected(snapshot.list, frame: snapshot.frame).map { Self.onScreen($0.texts).map(\.element) }
    }

    private func anchored(_ list: List, among kids: [Tree.Element], before branch: Tree.Element, _ geometry: Geometry) -> Bool {
        guard list.frame.maxY >= geometry.branch.minY - Self.anchorReach,
            let at = kids.firstIndex(where: { tree.same($0, list.root) }),
            let branchAt = kids.firstIndex(where: { tree.same($0, branch) })
        else { return false }
        return at < branchAt
    }

    private mutating func collected(_ root: Tree.Element, frame: CGRect) -> List? {
        var list = List(root: root, frame: frame, span: frame.minX...frame.maxX)
        return collect(root, depth: 0, blind: false, into: &list) ? list : nil
    }

    private mutating func collect(_ element: Tree.Element, depth: Int, blind: Bool, into list: inout List) -> Bool {
        guard list.visited < elements, !tree.timeUp else { return halt(.notWhole) }
        list.visited += 1
        guard let role = roleOf(element) else { return false }
        if role == webAreaRole { return halt(.pageInList) }
        if webAreaSkippedRoles.contains(role) { return structure(ofChildren: element, depth: depth, in: &list) }
        guard let subrole = read(element, kAXSubroleAttribute) else { return false }
        if let subrole, Self.leftOutInList(subrole, depth: depth) {
            return structure(ofChildren: element, depth: depth, in: &list)
        }
        let told = tree.frame(of: element)
        if Self.apart(told, role: role, subrole: subrole, span: list.span, depth: depth) {
            return structure(ofChildren: element, depth: depth, in: &list)
        }
        if role == kAXStaticTextRole as String {
            guard let frame = told, !blind else { return halt(.framesUnknown) }
            list.texts.append(Text(element: element, frame: frame))
            return true
        }
        guard let kids = children(of: element) else { return false }
        guard depth < Self.depthLimit || kids.isEmpty else { return halt(.notWhole) }
        if depth == 0 { list.rootChildren = kids }
        for kid in kids where !collect(kid, depth: depth + 1, blind: blind || told == nil, into: &list) { return false }
        return true
    }

    private static var anchorReach: CGFloat { 48 }

    private static func apart(_ frame: CGRect?, role: String, subrole: String?, span: ClosedRange<CGFloat>, depth: Int) -> Bool {
        if let frame, frame.isEmptyArea { return true }
        let marked = ConversationComposerRules.marksUnrelated(role) || subrole.map(ConversationComposerRules.marksUnrelated) == true
        guard depth > 0 else {
            return marked && subrole != webAreaMainSubrole || frame.map { !$0.overlapsSpan(span) } ?? false
        }
        if let frame, frame.minX < span.lowerBound - 1 || frame.maxX > span.upperBound + 1 { return true }
        return marked
    }

    private static func leftOutInList(_ subrole: String, depth: Int) -> Bool {
        guard depth > 0 else { return webAreaLeftOutSubroles.contains(subrole) && subrole != webAreaLogSubrole }
        return webAreaLeftOutSubroles.contains(subrole) || subrole == webAreaMainSubrole
    }

    private mutating func structure(ofChildren element: Tree.Element, depth: Int, in list: inout List) -> Bool {
        guard let kids = children(of: element) else { return false }
        guard depth < Self.depthLimit || kids.isEmpty else { return halt(.notWhole) }
        for kid in kids where !structure(of: kid, depth: depth + 1, in: &list) { return false }
        return true
    }

    private mutating func structure(of element: Tree.Element, depth: Int, in list: inout List) -> Bool {
        guard list.visited < elements, !tree.timeUp else { return halt(.notWhole) }
        list.visited += 1
        guard let role = roleOf(element) else { return false }
        if role == webAreaRole { return halt(.pageInList) }
        if role == kAXStaticTextRole as String { return true }
        return structure(ofChildren: element, depth: depth, in: &list)
    }
}

private extension CGRect {
    func overlapsSpan(_ span: ClosedRange<CGFloat>) -> Bool { maxX > span.lowerBound + 1 && minX < span.upperBound - 1 }
}
