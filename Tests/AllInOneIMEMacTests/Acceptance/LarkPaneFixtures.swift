import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import CoreGraphics
import Foundation
import Testing

struct LarkOutcome {
    var lines: [String]
    var source: FrontContext.Source?
    var refusal: String?
    var cutShort: Bool?
}

enum LarkReason {
    static let moreThanOneList = "more than one message list above the message box"
    static let pageInList = "a page inside the message list"
    static let leftOut = "the message box is in a part that is left out"
    static let notWhole = "the page could not be checked whole"
    static let dialog = "a dialog in the page"
    static let noFocus = "the message box does not have the focus"
    static let notInPage = "the message box is not in a page"
    static let noList = "no message list yet"
    static let framesUnknown = "the page did not tell where its text is on screen"
    static let unanswered = "a read in the page was not answered yet"
    static let noText = "a message has no text yet"
    static let changed = "the page changed while it was read"
}

enum LarkPane {
    static let characters = ReplyContext.Limits.message

    static func reason<Tree: AccessibilityTree>(of walk: ConversationWalk<Tree>) -> String? {
        let refusal = Mirror(reflecting: walk).descendant("webAreaRefusal", "some")
        return (refusal as? any RawRepresentable)?.rawValue as? String
    }

    static func outcome<Tree: AccessibilityTree>(_ tree: Tree, focused: Tree.Element, characters: Int = LarkPane.characters,
                                                 elements: Int = 6000) -> LarkOutcome {
        var walk = ConversationWalk(tree: tree, characters: characters, elements: elements)
        let source = walk.source(above: focused)
        let cut = Mirror(reflecting: walk).descendant("cutShort") as? Bool
        guard case let .conversation(_, messages, _)? = source else {
            return LarkOutcome(lines: [], source: source, refusal: reason(of: walk), cutShort: cut)
        }
        let lines = messages.flatMap { $0.split(separator: "\n").map(String.init) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return LarkOutcome(lines: lines, source: source, refusal: reason(of: walk), cutShort: cut)
    }

    static func outcome(_ parts: LarkParts, characters: Int = LarkPane.characters, elements: Int = 6000) -> LarkOutcome {
        let tree = LarkTree(LarkConversation.window(parts))
        return outcome(tree, focused: tree.focused, characters: characters, elements: elements)
    }

    static func outcome(_ body: [LarkNode], characters: Int = LarkPane.characters, elements: Int = 6000) -> LarkOutcome {
        let tree = LarkTree(LarkConversation.window(around: body))
        return outcome(tree, focused: tree.focused, characters: characters, elements: elements)
    }

    static func taken(_ lines: [String], from texts: [String]) -> [String] {
        texts.filter { text in lines.contains { $0.contains(text) } }
    }

    static func expectNothing(_ outcome: LarkOutcome, _ reason: String, because expected: String? = nil) {
        #expect(outcome.lines.isEmpty && outcome.source == nil, "\(reason): the read gave \(outcome.lines)")
        guard let expected else { return }
        #expect(outcome.refusal == expected, "\(reason): the reason was \(outcome.refusal ?? "none"), not \(expected)")
    }

    static func expectTranscript(_ outcome: LarkOutcome, _ reason: String, _ expected: [String] = LarkConversation.transcript) {
        #expect(outcome.source != nil && outcome.lines == expected, "\(reason): the read gave \(outcome.lines)")
        #expect(taken(outcome.lines, from: LarkConversation.outside).isEmpty, "\(reason): text outside the list was taken: \(outcome.lines)")
    }
}

final class LarkCalls: @unchecked Sendable {
    var count = 0
    var valueReads: [Int] = []
}

struct LarkWatchedTree: AccessibilityTree {
    let base: LarkTree
    var unansweredChildren: Set<Int> = []
    var unansweredRoles: Set<Int> = []
    var unansweredSubroles: Set<Int> = []
    var unansweredFocus: Set<Int> = []
    var unansweredValues: Set<Int> = []
    var focusLostAfterValueReads = false
    var reparent: [Int: Int] = [:]
    var timeUpAfter: Int?
    let calls = LarkCalls()

    var focused: Int { base.focused }
    var timeUp: Bool { timeUpAfter.map { calls.count >= $0 } ?? false }

    func string(_ element: Int, _ name: String) -> String? {
        calls.count += 1
        if name == kAXValueAttribute { calls.valueReads.append(element) }
        return name == kAXValueAttribute && unansweredValues.contains(element) ? nil : base.string(element, name)
    }

    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> {
        calls.count += 1
        if name == kAXValueAttribute { calls.valueReads.append(element) }
        if unansweredRoles.contains(element), name == kAXRoleAttribute { return .unanswered }
        if unansweredSubroles.contains(element), name == kAXSubroleAttribute { return .unanswered }
        if unansweredValues.contains(element), name == kAXValueAttribute { return .unanswered }
        return base.answer(element, name)
    }

    func answer(focusOf element: Int) -> AccessibilityAnswer<Bool> {
        calls.count += 1
        if timeUp { return .timeUp }
        if focusLostAfterValueReads, !calls.valueReads.isEmpty { return .told(false) }
        return unansweredFocus.contains(element) ? .unanswered : base.answer(focusOf: element)
    }

    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> {
        calls.count += 1
        return unansweredChildren.contains(element) ? .unanswered : base.answer(childrenOf: element)
    }

    func strings(_ element: Int, _ names: [String]) -> [String: String] {
        calls.count += 1
        return base.strings(element, names)
    }

    func parent(of element: Int) -> Int? {
        calls.count += 1
        return reparent[element] ?? base.parent(of: element)
    }

    func children(of element: Int) -> [Int] {
        calls.count += 1
        return base.children(of: element)
    }

    func frame(of element: Int) -> CGRect? {
        calls.count += 1
        return timeUp ? nil : base.frame(of: element)
    }
    func visibleText(of element: Int) -> String? { base.visibleText(of: element) }
    func selectsText(_ element: Int) -> Bool { base.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { base.same(element, other) }
}
