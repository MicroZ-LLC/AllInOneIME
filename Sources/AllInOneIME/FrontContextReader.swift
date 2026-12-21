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
        let started = ProcessInfo.processInfo.systemUptime
        guard decided(app, by: started + budget) else { return nil }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? app
        let pageTree = AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface(app)
        if pageTree { PageContextReader.wake(pid: pid) }
        defer { if pageTree { PageContextReader.release(pid: pid) } }
        let deadline = started + (pageTree ? wokenBudget : budget)
        PageContextReader.boundCalls()
        let application = AXUIElementCreateApplication(pid)
        let electron = wakesTree(app)
        let woken = electron ? FocusedField.element(in: app, chromium: true) : nil
        var settled: FrontContext.Source?
        var passwordTold = false
        let composer = composerApp(app, pageTree: pageTree) ? app : nil
        let focused = pageTree ? builtFocus(application, by: deadline, composerOf: composer, taking: { settled = $0 }, password: { passwordTold = true })
            : woken ?? ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25)
        guard !SecureInput.isOn, let focused else { throw FrontContextRefusal.privateField }
        if passwordTold { throw FrontContextRefusal.passwordField }
        if settled == nil { try checkPassword(focused, by: deadline) }
        var source: FrontContext.Source?
        if AppClass(app: app) == .chat {
            source = try composer == nil ? oldPathConversation(above: focused, app: app, in: application, deadline: deadline) : settled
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

    static func checkPassword(_ focused: AXUIElement, by deadline: TimeInterval) throws {
        switch passwordState(focused, by: deadline) {
        case false: break
        case true: throw FrontContextRefusal.passwordField
        case nil: throw FrontContextRefusal.privateField
        }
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

    static func decided(_ app: String, by limit: TimeInterval) -> Bool {
        guard AppClass(app: app) == .chat else { return true }
        let known = AllInOneIMEInputController.chromiumApps
        while known.isUnsettled(app) {
            guard !known.listingFailed(app) else { return false }
            guard ProcessInfo.processInfo.systemUptime + 0.1 < limit else { return false }
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    static func oldPathConversation(above focused: AXUIElement, app: String, in application: AXUIElement,
                                    deadline: TimeInterval) throws -> FrontContext.Source? {
        let source = conversation(above: focused, app: app, deadline: deadline)
        _ = try PageContextReader.checkedFocus(application, expected: focused)
        return source
    }

    static func conversation(above focused: AXUIElement, app: String, deadline: TimeInterval) -> FrontContext.Source? {
        var walk = conversationWalk(app: app, deadline: deadline)
        let source = walk.source(above: focused)
        if let refusal = walk.refusal { log.notice("front context: no conversation taken (\(refusal.rawValue, privacy: .public))") }
        if walk.cutShort { logCutShort() }
        return source
    }

    static func conversationWalk(app: String, deadline: TimeInterval) -> ConversationWalk<AXTree> {
        var walk = ConversationWalk(tree: AXTree(deadline: deadline), characters: ReplyContext.Limits.message,
                                    elements: PageContextReader.elementLimit)
        walk.tellsSides = ConversationRows.isBubbleChat(app)
        walk.readsWebArea = false
        return walk
    }

    static func logCutShort() {
        log.notice("front context: a read not answered in time cut the conversation's read short")
    }

    static func builtFocus(_ application: AXUIElement, by deadline: TimeInterval, composerOf app: String? = nil,
                           taking take: ((FrontContext.Source) -> Void)? = nil, password: (() -> Void)? = nil) -> AXUIElement? {
        var wait = ComposerWait()
        while true {
            guard !SecureInput.isOn else { return nil }
            switch focusPoll(application, by: deadline) {
            case .unanswered: if wait.graceOver { return nil }
            case .nothing: wait = ComposerWait()
            case let .focused(focused, role):
                let subrole = ConversationReader.string(focused, kAXSubroleAttribute, by: deadline, perCall: 0.25)
                if let app, let take, role == kAXTextAreaRole as String {
                    switch takeSettled(focused, in: application, app: app, wait: &wait, by: deadline, taking: take) {
                    case .taken: return focused
                    case .password:
                        password?()
                        return focused
                    case .refused: return nil
                    case .waiting: break
                    }
                } else if FrontWindowNodes.isFocusedField(role: role, subrole: subrole, editable: isEdited(focused, by: deadline)) {
                    return focused
                } else {
                    wait = ComposerWait()
                }
            }
            guard ProcessInfo.processInfo.systemUptime + 0.1 < deadline else { return nil }
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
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
