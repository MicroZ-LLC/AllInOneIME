import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

enum FrontContextReader {
    static let budget = PageContextReader.budget
    static let wokenBudget: TimeInterval = 6
    static let fallbackBudget: TimeInterval = 1.5
    static let safari = "com.apple.Safari"
    static let finder = "com.apple.finder"

    @MainActor
    static func reader(for app: String?) -> (@Sendable () throws -> FrontContext?)? {
        guard let app, !isOwn(app), AXIsProcessTrusted(), let pid = FocusedField.process(of: app), pid != getpid() else { return nil }
        let mouse = NSEvent.mouseLocation, height = NSScreen.screens.first?.frame.height ?? 0
        let pointer = CGPoint(x: mouse.x, y: height - mouse.y)
        return { try read(app: app, pid: pid, pointer: pointer) }
    }

    static func isOwn(_ app: String) -> Bool { app.lowercased().hasPrefix("com.allinoneime.") }

    static func wakesTree(_ app: String) -> Bool {
        AllInOneIMEInputController.chromiumApps.isElectron(app) && !FieldInfo(app: app).tellsNoField
    }

    static func read(app: String, pid: pid_t, pointer: CGPoint) throws -> FrontContext? {
        guard !SecureInput.isOn else { throw FrontContextRefusal.privateField }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? app
        let pageTree = AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface(app)
        if pageTree { PageContextReader.wake(pid: pid) }
        defer { if pageTree { PageContextReader.release(pid: pid) } }
        let deadline = ProcessInfo.processInfo.systemUptime + (pageTree ? wokenBudget : budget)
        PageContextReader.boundCalls()
        let application = AXUIElementCreateApplication(pid)
        let electron = wakesTree(app)
        let woken = electron ? FocusedField.element(in: app, chromium: true) : nil
        var settled: FrontContext.Source?
        let chat = AppClass(app: app) == .chat ? app : nil
        let focused = pageTree ? builtFocus(application, by: deadline, chatOf: chat, taking: { settled = $0 })
            : woken ?? ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25)
        guard !SecureInput.isOn, let focused else { throw FrontContextRefusal.privateField }
        switch passwordState(focused, by: deadline) {
        case false: break
        case true: throw FrontContextRefusal.passwordField
        case nil: throw FrontContextRefusal.privateField
        }
        var source: FrontContext.Source?
        if AppClass(app: app) == .chat {
            source = settled ?? conversation(above: focused, app: app, deadline: deadline)
        } else if pageTree || app == safari || electron {
            source = try PageContextReader.readPage(pid: pid, pointer: pointer, budget: pageTree ? wokenBudget : budget,
                                                    windowFocus: focused).map(FrontContext.Source.page)
        } else if app == finder {
            source = files(in: application, deadline: deadline)
        }
        var refusal: FrontContextRefusal?, walked = false
        let context = FrontContextWays.context(app: app, name: name, read: source, mayReadWindow: {
            do {
                _ = try PageContextReader.checkedFocus(application, expected: focused)
                return true
            } catch let error as FrontContextRefusal {
                refusal = error
                return false
            } catch {
                refusal = .privateField
                return false
            }
        }) {
            walked = true
            return FrontWindowReader(deadline: ProcessInfo.processInfo.systemUptime + fallbackBudget).read(application)
        }
        if let refusal { throw refusal }
        if walked { _ = try PageContextReader.checkedFocus(application, expected: focused) }
        return context
    }

    static func passwordState(_ element: AXUIElement, by deadline: TimeInterval = .infinity) -> Bool? {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return nil }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(0.25, left))))
        var role: CFTypeRef?, subrole: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        return FrontWindowNodes.isPassword(role: (roleRead, role), subrole: (subroleRead, subrole))
    }

    static func isNoPassword(_ element: AXUIElement, by deadline: TimeInterval = .infinity) -> Bool {
        passwordState(element, by: deadline) == false
    }

    static func conversation(above focused: AXUIElement, app: String, deadline: TimeInterval) -> FrontContext.Source? {
        var walk = conversationWalk(app: app, deadline: deadline, inWebArea: false)
        let source = walk.source(above: focused)
        if let refusal = walk.refusal { log.notice("front context: no conversation taken (\(refusal.rawValue, privacy: .public))") }
        if walk.cutShort { logCutShort() }
        return source
    }

    private static func conversationWalk(app: String, deadline: TimeInterval, inWebArea: Bool) -> ConversationWalk<AXTree> {
        var walk = ConversationWalk(tree: AXTree(deadline: deadline), characters: ReplyContext.Limits.message,
                                    elements: PageContextReader.elementLimit)
        walk.tellsSides = ConversationRows.isBubbleChat(app)
        walk.readsWebArea = inWebArea
        return walk
    }

    private static func logCutShort() {
        log.notice("front context: a read not answered in time cut the conversation's read short")
    }

    static let webAreaSettle: TimeInterval = 1
    static let refusedPageGrace: TimeInterval = 2

    private struct WebAreaWait {
        var web: AXUIElement?
        var since: TimeInterval?
        var refusedAt: TimeInterval?
        var logged: Set<String> = []

        mutating func follow(_ element: AXUIElement) {
            if let web, CFEqual(web, element) { return }
            self = WebAreaWait(web: element)
        }

        mutating func log(_ reason: String) -> Bool { logged.insert(reason).inserted }
    }

    private enum WebAreaStep {
        case taken, waiting, refused
    }

    static func builtFocus(_ application: AXUIElement, by deadline: TimeInterval, chatOf app: String? = nil,
                           taking take: ((FrontContext.Source) -> Void)? = nil) -> AXUIElement? {
        var wait = WebAreaWait()
        while true {
            guard !SecureInput.isOn else { return nil }
            if let focused = ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25),
               let role = ConversationReader.string(focused, kAXRoleAttribute, by: deadline, perCall: 0.25) {
                let subrole = ConversationReader.string(focused, kAXSubroleAttribute, by: deadline, perCall: 0.25)
                if FrontWindowNodes.isFocusedField(role: role, subrole: subrole, editable: isEdited(focused, by: deadline)) {
                    return focused
                }
                if let app, let take, role == webAreaRole {
                    switch takeSettled(focused, in: application, app: app, wait: &wait, by: deadline, taking: take) {
                    case .taken: return focused
                    case .refused: return nil
                    case .waiting: break
                    }
                } else {
                    wait = WebAreaWait()
                }
            } else {
                wait = WebAreaWait()
            }
            guard ProcessInfo.processInfo.systemUptime + 0.1 < deadline else { return nil }
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private static func takeSettled(_ web: AXUIElement, in application: AXUIElement, app: String, wait: inout WebAreaWait,
                                    by deadline: TimeInterval, taking take: (FrontContext.Source) -> Void) -> WebAreaStep {
        wait.follow(web)
        if let refusedAt = wait.refusedAt {
            return ProcessInfo.processInfo.systemUptime - refusedAt >= refusedPageGrace ? .refused : .waiting
        }
        guard let source = settledConversation(web, app: app, wait: &wait, by: deadline) else { return .waiting }
        guard let again = ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25),
              CFEqual(again, web) else {
            wait = WebAreaWait()
            return .waiting
        }
        take(source)
        return .taken
    }

    private static func settledConversation(_ web: AXUIElement, app: String, wait: inout WebAreaWait,
                                            by deadline: TimeInterval) -> FrontContext.Source? {
        guard !ConversationReader.children(web, by: deadline).isEmpty else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        let since = wait.since ?? now
        wait.since = since
        guard now - since >= webAreaSettle else { return nil }
        var walk = conversationWalk(app: app, deadline: deadline, inWebArea: true)
        let source = walk.source(above: web)
        if let reason = walk.webAreaRefusal {
            if !reason.isIncomplete { wait.refusedAt = ProcessInfo.processInfo.systemUptime }
            if wait.log(reason.rawValue) { log.notice("front context: no conversation taken (\(reason.rawValue, privacy: .public))") }
        }
        if walk.cutShort, wait.log("cut short") { logCutShort() }
        return source
    }

    static func isEdited(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        if ConversationReader.element(element, "AXEditableAncestor", by: deadline, perCall: 0.25) != nil { return true }
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue {
            return true
        }
        return ConversationReader.selectsText(element, by: deadline)
    }

    static func files(in application: AXUIElement, deadline: TimeInterval) -> FrontContext.Source? {
        guard let window = ConversationReader.element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.25)
        else { return nil }
        let folder = ConversationReader.string(window, kAXDocumentAttribute, by: deadline).flatMap(URL.init(string:))
        let mounts = FrontWindowNodes.mounts()
        let local = { (url: URL) in url.isFileURL && FrontWindowNodes.isLocal(url.path, mounts: mounts) }
        var files: [FrontContext.File] = []
        for item in selectedItems(in: window, deadline: deadline).prefix(50) {
            guard let name = itemName(item, deadline: deadline) else { continue }
            var url = itemURL(item, deadline: deadline)
            if url == nil, let folder, local(folder) {
                let candidate = folder.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: candidate.path) { url = candidate }
            }
            let contents = url.flatMap { local($0) ? FrontWindowNodes.plainText($0, limit: ReplyContext.Limits.message) : nil }
            files.append(FrontContext.File(name: name, path: url?.path, contents: contents))
        }
        return files.isEmpty ? nil : .files(files)
    }

    private static func selectedItems(in window: AXUIElement, deadline: TimeInterval) -> [AXUIElement] {
        var queue = [window], seen = 0
        while !queue.isEmpty, seen < 400, ProcessInfo.processInfo.systemUptime < deadline {
            let element = queue.removeFirst()
            seen += 1
            for name in [kAXSelectedRowsAttribute, kAXSelectedChildrenAttribute] {
                if let selected = elements(element, name), !selected.isEmpty { return selected }
            }
            queue += ConversationReader.children(element, by: deadline)
        }
        return []
    }

    private static func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? [AXUIElement]
    }

    private static func itemName(_ item: AXUIElement, deadline: TimeInterval) -> String? {
        if let name = ["AXFilename", kAXTitleAttribute, kAXValueAttribute]
            .lazy.compactMap({ ConversationReader.string(item, $0, by: deadline) }).first { return name }
        for child in ConversationReader.children(item, by: deadline) {
            if let name = itemName(child, deadline: deadline) { return name }
        }
        return nil
    }

    private static func itemURL(_ item: AXUIElement, deadline: TimeInterval, depth: Int = 0) -> URL? {
        if let url = ConversationReader.string(item, kAXURLAttribute, by: deadline).flatMap(URL.init(string:)), url.isFileURL {
            return url
        }
        guard depth < 3 else { return nil }
        return ConversationReader.children(item, by: deadline).lazy.compactMap { itemURL($0, deadline: deadline, depth: depth + 1) }.first
    }
}
