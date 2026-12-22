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
        let snapshot: ConversationListSnapshot<AXUIElement>
        let nodes: Int
        let lines: [String]
        func agrees(with other: CompleteRead) -> Bool {
            CFEqual(web, other.web) && CFEqual(snapshot.list, other.snapshot.list) && nodes == other.nodes && lines == other.lines
                && same(snapshot.contributors, other.snapshot.contributors)
        }
    }

    struct ComposerWait {
        var composer: AXUIElement?
        var since: TimeInterval?
        var refusedAt: TimeInterval?
        var lastRead: TimeInterval?
        var complete: CompleteRead?
        var isPassword = false
        var logged: Set<String> = []

        mutating func follow(_ element: AXUIElement) {
            if let composer, CFEqual(composer, element) { return }
            self = ComposerWait(composer: element)
        }

        mutating func log(_ reason: String) -> Bool { logged.insert(reason).inserted }

        mutating func refuse() { refusedAt = ProcessInfo.processInfo.systemUptime }

        mutating func loseFocus() { (since, complete) = (nil, nil) }

        var graceOver: Bool {
            refusedAt.map { ProcessInfo.processInfo.systemUptime - $0 >= FrontContextReader.refusedPageGrace } ?? false
        }
    }

    enum ComposerStep {
        case taken, waiting, refused, password
    }

    enum FocusPoll {
        case focused(AXUIElement, role: String)
        case nothing, unanswered
    }

    static func focusPoll(_ application: AXUIElement, by deadline: TimeInterval) -> FocusPoll {
        switch attribute(application, kAXFocusedUIElementAttribute, by: deadline) {
        case .unanswered: return .unanswered
        case .nothing: return .nothing
        case let .value(value):
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return .nothing }
            let element = unsafeDowncast(value, to: AXUIElement.self)
            switch attribute(element, kAXRoleAttribute, by: deadline) {
            case .unanswered: return .unanswered
            case let .value(role):
                let text = (role as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.flatMap { $0.isEmpty ? nil : FocusPoll.focused(element, role: $0) } ?? .unanswered
            case .nothing: return .unanswered
            }
        }
    }

    enum AttributeRead {
        case value(CFTypeRef), nothing, unanswered
    }

    static func attribute(_ element: AXUIElement, _ name: String, by deadline: TimeInterval) -> AttributeRead {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return .unanswered }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(0.25, left))))
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, name as CFString, &value) {
        case .success: return value.map(AttributeRead.value) ?? .nothing
        case .noValue, .attributeUnsupported: return .nothing
        default: return .unanswered
        }
    }

    static func takeSettled(_ composer: AXUIElement, in application: AXUIElement, app: String, wait: inout ComposerWait,
                            by deadline: TimeInterval, taking take: (FrontContext.Source) -> Void) -> ComposerStep {
        wait.follow(composer)
        if wait.refusedAt != nil { return wait.graceOver ? .refused : .waiting }
        switch AXTree(deadline: deadline).answer(focusOf: composer) {
        case .told(true): break
        case .told(false):
            wait.loseFocus()
            return .waiting
        case .unanswered, .timeUp: return .waiting
        }
        guard let source = settledConversation(composer, in: application, app: app, wait: &wait, by: deadline) else {
            return wait.isPassword ? .password : .waiting
        }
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
        guard let source, case let .conversation(_, lines, _) = source, let web = walk.webArea,
              let snapshot = walk.messageListSnapshot else {
            wait.complete = nil
            return nil
        }
        let read = CompleteRead(web: web, snapshot: snapshot, nodes: walk.messageNodes, lines: lines)
        var checked = wait.complete == nil ? Recheck.holds : withoutDialog(read.web, by: deadline)
        if checked == .holds { checked = recheck(composer, read, checksNewest: wait.complete != nil, in: application, by: deadline) }
        switch checked {
        case .holds: break
        case .unsure: return nil
        case .changed:
            wait = ComposerWait()
            return nil
        case .password:
            (wait.isPassword, wait.complete) = (true, nil)
            wait.refuse()
            return nil
        case .refused:
            wait.complete = nil
            wait.refuse()
            return nil
        case .incomplete:
            wait.complete = nil
            return nil
        }
        guard passwordClear(composer, wait: &wait, by: deadline) else {
            wait.complete = nil
            return nil
        }
        let previous = wait.complete
        wait.complete = read
        guard let previous, previous.agrees(with: read) else { return nil }
        return source
    }

    private static func passwordClear(_ composer: AXUIElement, wait: inout ComposerWait, by deadline: TimeInterval) -> Bool {
        switch passwordState(composer, by: deadline) {
        case false: return true
        case true:
            (wait.isPassword, wait.complete) = (true, nil)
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

    enum Recheck {
        case holds, unsure, changed, password, refused, incomplete
    }

    private static func reread(_ snapshot: ConversationListSnapshot<AXUIElement>, in tree: AXTree) -> Recheck? {
        guard let frame = tree.frame(of: snapshot.list) else { return .unsure }
        guard frame == snapshot.frame else { return .changed }
        guard case let .told(newest) = tree.answer(snapshot.newest, kAXValueAttribute) else { return .unsure }
        guard newest == snapshot.newestValue else { return .changed }
        let walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: PageContextReader.elementLimit)
        guard let texts = walk.texts(of: snapshot) else { return .unsure }
        return same(texts, snapshot.texts) ? nil : .incomplete
    }

    private static func withoutDialog(_ page: AXUIElement, by deadline: TimeInterval) -> Recheck {
        let walk = ConversationWalk(tree: AXTree(deadline: deadline), characters: ReplyContext.Limits.message,
                                    elements: PageContextReader.elementLimit)
        return walk.dialog(in: page).map { $0 ? .refused : .holds } ?? .unsure
    }

    private static func recheck(_ composer: AXUIElement, _ read: CompleteRead, checksNewest: Bool, in application: AXUIElement,
                                by deadline: TimeInterval) -> Recheck {
        let tree = AXTree(deadline: deadline)
        if checksNewest, let early = reread(read.snapshot, in: tree) { return early }
        switch focusPoll(application, by: deadline) {
        case .unanswered: return .unsure
        case .nothing: return .changed
        case let .focused(element, _): guard CFEqual(element, composer) else { return .changed }
        }
        switch tree.answer(focusOf: composer) {
        case .told(true): break
        case .told(false): return .changed
        case .unanswered, .timeUp: return .unsure
        }
        guard case let .told(role) = tree.answer(composer, kAXRoleAttribute),
              case let .told(subrole) = tree.answer(composer, kAXSubroleAttribute) else { return .unsure }
        if role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole as String { return .password }
        guard ConversationComposerRules.allows(role: role, subrole: subrole) else { return .changed }
        return chain(of: composer, read, tree)
    }

    private static func chain(of composer: AXUIElement, _ read: CompleteRead, _ tree: AXTree) -> Recheck {
        var current = composer
        var onChain = false
        for _ in 0..<48 {
            guard let parent = tree.parent(of: current),
                  case let .told(told) = tree.answer(parent, kAXRoleAttribute), let role = told, !role.isEmpty,
                  case let .told(subrole) = tree.answer(parent, kAXSubroleAttribute),
                  case let .told(kids) = tree.answer(childrenOf: parent) else { return .unsure }
            if role == webAreaRole {
                guard CFEqual(parent, read.web), onChain || CFEqual(parent, read.snapshot.parent),
                      kids.contains(where: { CFEqual($0, current) }) else { return .changed }
                return listed(read.snapshot, in: tree)
            }
            if ConversationComposerRules.refuses(role: role, subrole: subrole) { return .refused }
            guard kids.contains(where: { CFEqual($0, current) }) else { return .changed }
            onChain = onChain || CFEqual(parent, read.snapshot.parent)
            current = parent
        }
        return .unsure
    }

    private static func listed(_ snapshot: ConversationListSnapshot<AXUIElement>, in tree: AXTree) -> Recheck {
        guard case let .told(parentChildren) = tree.answer(childrenOf: snapshot.parent),
              case let .told(listChildren) = tree.answer(childrenOf: snapshot.list),
              let frame = tree.frame(of: snapshot.list) else { return .unsure }
        guard same(parentChildren, snapshot.parentChildren), same(listChildren, snapshot.listChildren),
              frame == snapshot.frame else { return .changed }
        return stillListed(snapshot.newest, below: snapshot.list, in: tree)
    }

    private static func stillListed(_ element: AXUIElement, below list: AXUIElement, in tree: AXTree) -> Recheck {
        var current = element
        for _ in 0..<48 {
            guard let parent = tree.parent(of: current), case let .told(kids) = tree.answer(childrenOf: parent) else { return .unsure }
            guard kids.contains(where: { CFEqual($0, current) }) else { return .changed }
            if CFEqual(parent, list) { return .holds }
            current = parent
        }
        return .changed
    }

    private static func same(_ one: [AXUIElement], _ other: [AXUIElement]) -> Bool {
        one.count == other.count && zip(one, other).allSatisfy { CFEqual($0, $1) }
    }
}
