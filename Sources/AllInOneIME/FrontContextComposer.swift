import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation

extension FrontContextReader {
    static let webAreaSettle: TimeInterval = 1
    static let refusedPageGrace: TimeInterval = 2
    static let completeReadGap: TimeInterval = 0.3

    static func composerApp(_ app: String, pageTree: Bool) -> Bool {
        pageTree && AppClass(app: app) == .chat && !AllInOneIMEInputController.chromiumApps.isWebViewHost(app)
    }

    struct CompleteRead {
        let web: AXUIElement
        let list: AXUIElement
        let listParent: AXUIElement
        let nodes: Int
        let lines: [String]
        func agrees(with other: CompleteRead) -> Bool {
            CFEqual(web, other.web) && CFEqual(list, other.list) && nodes == other.nodes && lines == other.lines
        }
    }

    struct ComposerWait {
        var composer: AXUIElement?
        var since: TimeInterval?
        var refusedAt: TimeInterval?
        var lastRead: TimeInterval?
        var complete: CompleteRead?
        var logged: Set<String> = []

        mutating func follow(_ element: AXUIElement) {
            if let composer, CFEqual(composer, element) { return }
            self = ComposerWait(composer: element)
        }

        mutating func log(_ reason: String) -> Bool { logged.insert(reason).inserted }

        mutating func refuse() { refusedAt = ProcessInfo.processInfo.systemUptime }

        mutating func loseFocus() { (since, complete) = (nil, nil) }
    }

    enum ComposerStep {
        case taken, waiting, refused
    }

    static func takeSettled(_ composer: AXUIElement, in application: AXUIElement, app: String, wait: inout ComposerWait,
                            by deadline: TimeInterval, taking take: (FrontContext.Source) -> Void) -> ComposerStep {
        wait.follow(composer)
        if let refusedAt = wait.refusedAt {
            return ProcessInfo.processInfo.systemUptime - refusedAt >= refusedPageGrace ? .refused : .waiting
        }
        switch AXTree(deadline: deadline).answer(focusOf: composer) {
        case .told(true): break
        case .told(false):
            wait.loseFocus()
            return .waiting
        case .unanswered, .timeUp: return .waiting
        }
        guard let source = settledConversation(composer, in: application, app: app, wait: &wait, by: deadline) else { return .waiting }
        take(source)
        return .taken
    }

    private static func settledConversation(_ composer: AXUIElement, in application: AXUIElement, app: String,
                                            wait: inout ComposerWait, by deadline: TimeInterval) -> FrontContext.Source? {
        let now = ProcessInfo.processInfo.systemUptime
        let since = wait.since ?? now
        wait.since = since
        guard now - since >= webAreaSettle else { return nil }
        if let last = wait.lastRead, now - last < completeReadGap { return nil }
        guard passwordClear(composer, wait: &wait, by: deadline) else { return nil }
        var walk = conversationWalk(app: app, deadline: deadline)
        let source = walk.source(composer: composer)
        note(walk, in: &wait)
        defer { wait.lastRead = ProcessInfo.processInfo.systemUptime }
        if walk.webAreaRefusal == .noFocus { wait.loseFocus() }
        guard let source, case let .conversation(_, lines, _) = source, let web = walk.webArea, let list = walk.messageList,
              let listParent = walk.messageListParent else {
            wait.complete = nil
            return nil
        }
        let read = CompleteRead(web: web, list: list, listParent: listParent, nodes: walk.messageNodes, lines: lines)
        guard stillHolds(composer, read, in: application, by: deadline) else {
            wait = ComposerWait()
            return nil
        }
        let previous = wait.complete
        wait.complete = read
        guard let previous, previous.agrees(with: read), passwordClear(composer, wait: &wait, by: deadline) else { return nil }
        return source
    }

    private static func passwordClear(_ composer: AXUIElement, wait: inout ComposerWait, by deadline: TimeInterval) -> Bool {
        switch passwordState(composer, by: deadline) {
        case false: return true
        case true:
            wait.refuse()
            return false
        case nil: return false
        }
    }

    private static func note(_ walk: ConversationWalk<AXTree>, in wait: inout ComposerWait) {
        if let reason = walk.webAreaRefusal {
            if !reason.isIncomplete { wait.refuse() }
            if wait.log(reason.rawValue) { log.notice("front context: no conversation taken (\(reason.rawValue, privacy: .public))") }
        }
        if walk.cutShort, wait.log("cut short") { logCutShort() }
    }

    private static func stillHolds(_ composer: AXUIElement, _ read: CompleteRead, in application: AXUIElement,
                                   by deadline: TimeInterval) -> Bool {
        guard let again = ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25),
              CFEqual(again, composer) else { return false }
        let tree = AXTree(deadline: deadline)
        guard case .told(true) = tree.answer(focusOf: composer) else { return false }
        var current = composer
        var onChain = false
        for _ in 0..<48 {
            guard let parent = tree.parent(of: current),
                  case let .told(told) = tree.answer(parent, kAXRoleAttribute), let role = told, !role.isEmpty else { return false }
            onChain = onChain || CFEqual(parent, read.listParent)
            if role == webAreaRole { return CFEqual(parent, read.web) && onChain && listed(read, in: tree) }
            current = parent
        }
        return false
    }

    private static func listed(_ read: CompleteRead, in tree: AXTree) -> Bool {
        guard case let .told(children) = tree.answer(childrenOf: read.listParent) else { return false }
        return children.contains { CFEqual($0, read.list) }
    }
}
