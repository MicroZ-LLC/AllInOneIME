import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// MARK: - What goes, and the checks of FrontContextPageScope*AcceptanceTests (see FrontContextPageScopeRig.swift)

extension PageScopeRig {
    static let english = InterfaceWords(language: "en"), chinese = InterfaceWords(chinese: true)

    static func context(_ page: PageNode, title: String = title, selection: String? = nil) -> PageContext {
        PageContext.make(page: page, url: url, title: title, selection: selection, viewport: window)
    }

    static func front(_ page: PageNode, title: String = title, selection: String? = nil) -> FrontContext {
        FrontContext(app: app, source: .page(context(page, title: title, selection: selection)))
    }

    /// The same page with no thread taken.
    static func asBefore(_ front: FrontContext) -> FrontContext {
        guard case var .page(context) = front.source else { return front }
        context.thread = nil
        return FrontContext(app: front.app, source: .page(context))
    }

    /// The title, the URL and the selection (if any), each on a line.
    static func head(_ title: String = title, selection: String? = nil) -> String {
        ([title, url] + (selection.map { [$0] } ?? [])).joined(separator: "\n") + "\n"
    }

    /// What follows the title, the URL (and the selection) in `sent`.
    static func scopePart(_ sent: String, selection: String? = nil) -> String {
        let head = head(selection: selection)
        return sent.hasPrefix(head) ? String(sent.dropFirst(head.count)) : sent
    }

    static func occurrences(_ word: String, in text: String) -> Int { text.components(separatedBy: word).count - 1 }

    /// The messages (`body(n)`) in `sent`.
    static func kept(_ sent: String, of count: Int, marker: (Int) -> String = { PageScopeRig.body($0) }) -> [Int] {
        (1...count).filter { sent.contains(marker($0)) }
    }

    /// What each command that takes the page sends with the caret in `page`'s box: "@ this" (a request pointing at the
    /// window in front: `Prompt.withFrontContext`) at each request limit, `@agent`'s prompt, `@reply`'s message.
    static func commands(_ page: PageNode) -> [(name: String, text: String)] {
        let context = context(page), front = FrontContext(app: app, source: .page(context))
        return limits.map { ("@ this, \($0)", Prompt.withFrontContext("@ summarize this", front, limit: $0)) }
            + [("@agent", context.prompt(request: "@agent summarize this")),
               ("@reply", Prompt.replyMessage("<intent>agree</intent>", page: context))]
    }

    /// The `domID` of the node `threadScope` takes ("nothing": none, the visible page goes).
    static func taken(_ page: PageNode) -> String {
        guard let node = PageContext.threadScope(in: page, viewport: window) else { return "nothing" }
        return node.domID ?? "a node with no id (\(node.role) \(node.subrole ?? ""))"
    }

    /// A scope applies (A2): scoped, no visible page; the window-in-front text is the title, the URL and the scope's
    /// text (at most 2000 characters, D21) holding each of `kept` and none of `left` (outside the scope: never in any
    /// command) nor of `cut` (in the scope but past what goes of it), at each of `limits`; `@agent`'s and `@reply`'s
    /// layers carry `<thread>`, never `<visible>`, and none of `left` anywhere; the chip (A2) and `threadPane` name the
    /// thread or the pane; `threadScope` takes the node `node` names.
    static func expectScoped(_ page: PageNode, holds kept: [String], not left: [String] = notTheThread, cut: [String] = [],
                             chip: PageScopeChip?, node: String? = nil, limits: [Int] = limits, boxShown: Bool = true,
                             _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let context = context(page)
        let front = FrontContext(app: app, source: .page(context))
        #expect(context.scoped, "\(what): not scoped", sourceLocation: sourceLocation)
        #expect(context.visible == nil, "\(what): the visible page goes too: \(context.visible ?? "")",
                sourceLocation: sourceLocation)
        #expect(context.thread != nil, "\(what): no thread or pane taken", sourceLocation: sourceLocation)
        #expect((context.thread ?? "").count <= scopeMost, "\(what): the scope's text is \((context.thread ?? "").count)",
                sourceLocation: sourceLocation)
        if let node {
            #expect(taken(page) == node, "\(what): threadScope takes \(taken(page)), not \(node)", sourceLocation: sourceLocation)
        }
        for limit in limits {
            let sent = front.text(limit: limit)
            #expect(sent.count <= limit, "\(what), \(limit): \(sent.count) characters", sourceLocation: sourceLocation)
            #expect(sent.hasPrefix(head()), "\(what), \(limit): not the title and URL first: \(sent)",
                    sourceLocation: sourceLocation)
            #expect(scopePart(sent).count <= scopeMost, "\(what), \(limit): the scope's text is \(scopePart(sent).count)",
                    sourceLocation: sourceLocation)
            if boxShown {
                #expect(occurrences(here, in: sent) == 1, "\(what), \(limit): the box's line not once: \(sent)",
                        sourceLocation: sourceLocation)
            }
            for word in kept {
                #expect(sent.contains(word), "\(what), \(limit): \"\(word)\" isn't sent: \(sent)", sourceLocation: sourceLocation)
            }
            for word in left + cut {
                #expect(!sent.contains(word), "\(what), \(limit): \"\(word)\" is sent: \(sent)", sourceLocation: sourceLocation)
            }
        }
        expectLayers(context, holds: kept, not: left, what, sourceLocation: sourceLocation)
        switch chip {
        case .thread?:
            #expect(!context.threadPane, "\(what): taken as the box's pane", sourceLocation: sourceLocation)
            #expect(front.chip(english) == "Page: \(title) · this thread", "\(what): \(front.chip(english))",
                    sourceLocation: sourceLocation)
            #expect(front.chip(chinese) == "网页：\(title) · 这段对话", "\(what): \(front.chip(chinese))",
                    sourceLocation: sourceLocation)
        case .pane?:
            #expect(context.threadPane, "\(what): taken as a thread", sourceLocation: sourceLocation)
            #expect(front.chip(english) == "Page: \(title) · this pane", "\(what): \(front.chip(english))",
                    sourceLocation: sourceLocation)
            #expect(front.chip(chinese) == "网页：\(title) · 这一栏", "\(what): \(front.chip(chinese))",
                    sourceLocation: sourceLocation)
        case nil:
            break
        }
    }

    /// `@agent`'s and `@reply`'s layers: `<thread>` holding `kept`, never `<visible>`, none of `left` anywhere (A2).
    static func expectLayers(_ context: PageContext, holds kept: [String], not left: [String], _ what: String,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        let layers = context.layers()
        #expect(layers.contains { $0.hasPrefix("<thread>") }, "\(what): no <thread>: \(layers)", sourceLocation: sourceLocation)
        #expect(!layers.contains { $0.hasPrefix("<visible>") }, "\(what): <visible>: \(layers)", sourceLocation: sourceLocation)
        let prompt = context.prompt(request: "@agent summarize this")
        let reply = Prompt.replyMessage("<intent>agree</intent>", page: context)
        let thread = PageContextAcceptanceTests.tagBody("thread", in: prompt) ?? ""
        for word in kept {
            #expect(thread.contains(word), "\(what): \"\(word)\" isn't in @agent's <thread>: \(thread)",
                    sourceLocation: sourceLocation)
        }
        for word in left {
            #expect(!prompt.contains(word), "\(what): \"\(word)\" is in @agent's prompt: \(prompt)", sourceLocation: sourceLocation)
            #expect(!reply.contains(word), "\(what): \"\(word)\" is in @reply's message: \(reply)", sourceLocation: sourceLocation)
        }
    }

    /// No scope (A1, C15): the whole visible page goes, as before, `first` (each pane's first words) in it.
    static func expectAsBefore(_ page: PageNode, first: [String], _ what: String,
                               sourceLocation: SourceLocation = #_sourceLocation) {
        let context = context(page)
        let front = FrontContext(app: app, source: .page(context))
        #expect(!context.scoped, "\(what): scoped", sourceLocation: sourceLocation)
        #expect(context.thread == nil, "\(what): a thread is taken: \(context.thread ?? "")", sourceLocation: sourceLocation)
        #expect(taken(page) == "nothing", "\(what): threadScope takes \(taken(page))", sourceLocation: sourceLocation)
        let visible = context.visible ?? ""
        for word in first {
            #expect(visible.contains(word), "\(what): \"\(word)\" isn't in the visible page: \(visible)",
                    sourceLocation: sourceLocation)
        }
        for limit in limits {
            let sent = front.text(limit: limit)
            #expect(sent.count <= limit, "\(what), \(limit): \(sent.count) characters", sourceLocation: sourceLocation)
            #expect(sent.hasPrefix(head()), "\(what), \(limit): not the title and URL first: \(sent)",
                    sourceLocation: sourceLocation)
            let rest = scopePart(sent)
            #expect(visible.hasPrefix(rest.hasSuffix("…") ? String(rest.dropLast()) : rest),
                    "\(what), \(limit): not the visible page from its start: \(sent)", sourceLocation: sourceLocation)
            #expect(sent == asBefore(front).text(limit: limit), "\(what), \(limit): \(sent)", sourceLocation: sourceLocation)
        }
        #expect(front.chip(english) == "Page: \(title)", "\(what): \(front.chip(english))", sourceLocation: sourceLocation)
        #expect(front.chip(chinese) == "网页：\(title)", "\(what): \(front.chip(chinese))", sourceLocation: sourceLocation)
        let layers = context.layers()
        #expect(layers.contains { $0.hasPrefix("<visible>") }, "\(what): no <visible>: \(layers)", sourceLocation: sourceLocation)
        #expect(!layers.contains { $0.hasPrefix("<thread>") }, "\(what): <thread>: \(layers)", sourceLocation: sourceLocation)
    }

    /// Scoped, but the scope shows nothing (A3): no thread, no visible page, the window-in-front read empty, neither
    /// `<thread>` nor `<visible>` in the layers, none of `left` in any command.
    static func expectNothing(_ page: PageNode, not left: [String], _ what: String,
                              sourceLocation: SourceLocation = #_sourceLocation) {
        let context = context(page)
        let front = FrontContext(app: app, source: .page(context))
        #expect(context.scoped, "\(what): not scoped", sourceLocation: sourceLocation)
        #expect(context.thread == nil, "\(what): a thread: \(context.thread ?? "")", sourceLocation: sourceLocation)
        #expect(context.visible == nil, "\(what): the visible page: \(context.visible ?? "")", sourceLocation: sourceLocation)
        #expect(front.isEmpty, "\(what): not empty: \(front.text(limit: 4000))", sourceLocation: sourceLocation)
        let layers = context.layers()
        #expect(!layers.contains { $0.hasPrefix("<thread>") || $0.hasPrefix("<visible>") }, "\(what): \(layers)",
                sourceLocation: sourceLocation)
        let prompt = context.prompt(request: "@agent draft an opening")
        let reply = Prompt.replyMessage("<intent>hello</intent>", page: context)
        for word in left {
            for limit in limits {
                #expect(!front.text(limit: limit).contains(word), "\(what), \(limit): \"\(word)\" is sent",
                        sourceLocation: sourceLocation)
            }
            #expect(!prompt.contains(word), "\(what): \"\(word)\" is in @agent's prompt: \(prompt)", sourceLocation: sourceLocation)
            #expect(!reply.contains(word), "\(what): \"\(word)\" is in @reply's message: \(reply)", sourceLocation: sourceLocation)
        }
    }
}
