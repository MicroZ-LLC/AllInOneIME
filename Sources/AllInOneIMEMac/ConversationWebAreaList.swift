import ApplicationServices
import CoreGraphics

extension ConversationWebArea {
    private struct Geometry {
        let area: CGRect, branch: CGRect, composer: CGRect

        func admits(_ frame: CGRect) -> Bool {
            !frame.isEmptyArea && frame.maxY <= branch.minY + 1 && frame.minX >= area.minX - 1 && frame.maxX <= area.maxX + 1
                && frame.minX <= composer.midX && composer.midX <= frame.maxX
        }
    }

    mutating func list(above composer: Tree.Element, chain: [Tree.Element]) -> List? {
        guard let composerFrame = tree.frame(of: composer), !composerFrame.isEmptyArea else { return stop(.framesUnknown) }
        var (branch, branchFrame) = (composer, composerFrame)
        for ancestor in chain {
            guard let area = framed(ancestor), let others = framedChildren(of: ancestor, besides: branch) else { return nil }
            if branchFrame.minY - area.minY > branchFrame.height {
                return listAmong(others, Geometry(area: area, branch: branchFrame, composer: composerFrame))
            }
            (branch, branchFrame) = (ancestor, area)
        }
        return stop(.noList)
    }

    private mutating func framedChildren(of ancestor: Tree.Element, besides branch: Tree.Element)
        -> [(element: Tree.Element, frame: CGRect)]? {
        guard let kids = children(of: ancestor) else { return nil }
        var others: [(element: Tree.Element, frame: CGRect)] = []
        for kid in kids where !tree.same(kid, branch) {
            guard let frame = framed(kid) else { return nil }
            others.append((kid, frame))
        }
        return others
    }

    private mutating func listAmong(_ others: [(element: Tree.Element, frame: CGRect)], _ geometry: Geometry) -> List? {
        var found: [List] = []
        for other in others where geometry.admits(other.frame) {
            guard let list = collected(other.element, frame: other.frame) else { return nil }
            if !list.texts.isEmpty { found.append(list) }
        }
        if found.count > 1 { return stop(.moreThanOneList) }
        return found.first ?? stop(.noList)
    }

    private mutating func collected(_ root: Tree.Element, frame: CGRect) -> List? {
        var list = List(root: root, span: frame.minX...frame.maxX)
        return collect(root, depth: 0, into: &list) ? list : nil
    }

    private mutating func collect(_ element: Tree.Element, depth: Int, into list: inout List) -> Bool {
        guard list.visited < elements, !tree.timeUp else { return halt(.notWhole) }
        list.visited += 1
        guard let role = read(element, kAXRoleAttribute) else { return false }
        if role == webAreaRole { return halt(.pageInList) }
        if role.map(webAreaInputRoles.contains) == true { return true }
        if role.map(webAreaSkippedRoles.contains) == true { return structure(ofChildren: element, depth: depth, in: &list) }
        guard let subrole = read(element, kAXSubroleAttribute) else { return false }
        if let subrole, webAreaLeftOutSubroles.contains(subrole), depth > 0 || subrole != webAreaLogSubrole {
            return structure(ofChildren: element, depth: depth, in: &list)
        }
        let frame = tree.frame(of: element)
        if let frame, frame.isEmptyArea || !frame.overlapsSpan(list.span) {
            return structure(ofChildren: element, depth: depth, in: &list)
        }
        if role == kAXStaticTextRole as String {
            guard let frame else { return halt(.framesUnknown) }
            list.texts.append(Text(element: element, frame: frame))
            return true
        }
        guard let kids = children(of: element) else { return false }
        guard depth < Self.depthLimit || kids.isEmpty else { return halt(.notWhole) }
        for kid in kids where !collect(kid, depth: depth + 1, into: &list) { return false }
        return true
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
        guard let role = read(element, kAXRoleAttribute) else { return false }
        if role == webAreaRole { return halt(.pageInList) }
        if role.map(webAreaInputRoles.contains) == true || role == kAXStaticTextRole as String { return true }
        return structure(ofChildren: element, depth: depth, in: &list)
    }
}

private extension CGRect {
    func overlapsSpan(_ span: ClosedRange<CGFloat>) -> Bool { maxX > span.lowerBound + 1 && minX < span.upperBound - 1 }
}
