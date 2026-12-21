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
        let nodes: Int
        let endedAt: TimeInterval
    }

    struct ComposerWait {
        var composer: AXUIElement?
        var since: TimeInterval?
        var refusedAt: TimeInterval?
        var complete: CompleteRead?
        var logged: Set<String> = []

        mutating func follow(_ element: AXUIElement) {
            if let composer, CFEqual(composer, element) { return }
            self = ComposerWait(composer: element)
        }

        mutating func log(_ reason: String) -> Bool { logged.insert(reason).inserted }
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
        if let previous = wait.complete, now - previous.endedAt < completeReadGap { return nil }
        var walk = conversationWalk(app: app, deadline: deadline)
        let source = walk.source(composer: composer)
        note(walk, in: &wait)
        guard source != nil, let web = walk.webArea else {
            wait.complete = nil
            return nil
        }
        guard stillHolds(composer, web: web, in: application, by: deadline) else {
            wait = ComposerWait()
            return nil
        }
        let read = CompleteRead(web: web, nodes: walk.messageNodes, endedAt: ProcessInfo.processInfo.systemUptime)
        let previous = wait.complete
        wait.complete = read
        guard let previous, CFEqual(previous.web, web), previous.nodes == read.nodes else { return nil }
        return source
    }

    private static func note(_ walk: ConversationWalk<AXTree>, in wait: inout ComposerWait) {
        if let reason = walk.webAreaRefusal {
            if !reason.isIncomplete { wait.refusedAt = ProcessInfo.processInfo.systemUptime }
            if wait.log(reason.rawValue) { log.notice("front context: no conversation taken (\(reason.rawValue, privacy: .public))") }
        }
        if walk.cutShort, wait.log("cut short") { logCutShort() }
    }

    private static func stillHolds(_ composer: AXUIElement, web: AXUIElement, in application: AXUIElement,
                                   by deadline: TimeInterval) -> Bool {
        guard let again = ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25),
              CFEqual(again, composer) else { return false }
        let tree = AXTree(deadline: deadline)
        guard case .told(true) = tree.answer(focusOf: composer) else { return false }
        var current = composer
        for _ in 0..<48 {
            guard let parent = tree.parent(of: current) else { return false }
            if tree.string(parent, kAXRoleAttribute) == webAreaRole { return CFEqual(parent, web) }
            current = parent
        }
        return false
    }
}
