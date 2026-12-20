import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

/// The window the field is in, read for a request that points at it (`FrontContext`, `SessionServices.frontContext`;
/// the core decides when, and what of it goes): through Accessibility only, never the screen, and never asked for here
/// (`AXIsProcessTrusted`). By the app: a chat app's conversation above the field (`ConversationWalk`), a page
/// (`PageContextReader`: in an app whose page tree is woken with `AXEnhancedUserInterface`, every Chromium browser the
/// input method knows and a web view host, `ChromiumApps.Known.wakesWithEnhancedUserInterface`, its page tree woken for
/// the read and let go after, as `@agent`'s; Safari's, always built), an Electron app's page (its tree woken once, as its
/// fields' reads wake it: `FocusedField`), Finder's selected files, and any other app's focused window, its visible text
/// (`FrontWindowReader`); a way that reads nothing falls back to the window's text, but a chat app's, whose window holds
/// other conversations: nothing readable then (`FrontContextWays`). Nothing during secure input (asked
/// again after an Electron app's wake), nothing where the focused element can't be told to be no password field
/// (`isNoPassword`), nothing of the input method's own windows, no file on a volume that isn't this Mac's; within the
/// budgets below, off the main thread. Nil: nothing readable (an app that shows Accessibility nothing, as WeChat 4). Nothing
/// of it is logged here.
enum FrontContextReader {
    /// How long the focused element, a conversation and Finder's selection are read for.
    static let budget = PageContextReader.budget
    /// How long a page whose page tree was woken just now (a Chromium browser's, a web view host's) is waited for and
    /// read: the tree takes 1 to 4 s to be built.
    static let wokenBudget: TimeInterval = 6
    /// How long the window's own text is read for once a way read nothing: its own time, not what that way left.
    static let fallbackBudget: TimeInterval = 1.5
    static let safari = "com.apple.Safari"
    static let finder = "com.apple.finder"

    /// The reader for `app` (the app being typed in), made on the main thread, where the pointer is read; nil where
    /// nothing can be read (no Accessibility, no such process, the input method's own app).
    @MainActor
    static func reader(for app: String?) -> (@Sendable () throws -> FrontContext?)? {
        guard let app, !isOwn(app), AXIsProcessTrusted(), let pid = FocusedField.process(of: app), pid != getpid() else { return nil }
        let mouse = NSEvent.mouseLocation, height = NSScreen.screens.first?.frame.height ?? 0
        let pointer = CGPoint(x: mouse.x, y: height - mouse.y)  // top-left origin, as Accessibility has it
        return { try read(app: app, pid: pid, pointer: pointer) }
    }

    /// The input method's own apps (the input method, its settings, its installer): never read.
    static func isOwn(_ app: String) -> Bool { app.lowercased().hasPrefix("com.allinoneime.") }

    /// Whether `app` is an Electron app whose tree is woken for its fields (`AllInOneIMEInputController.wakesTree`'s rule).
    static func wakesTree(_ app: String) -> Bool {
        AllInOneIMEInputController.chromiumApps.isElectron(app) && !FieldInfo(app: app).tellsNoField
    }

    /// The window in front of `pid` (`app`), as `reader` says, named as the app is (its localized name). Any thread but
    /// the main one.
    static func read(app: String, pid: pid_t, pointer: CGPoint) throws -> FrontContext? {
        guard !SecureInput.isOn else { throw FrontContextRefusal.privateField }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? app
        // A Chromium browser or a web view host (Microsoft Teams) tells no field of its page until its page tree is woken
        // (a browser's password check answers unknown then: `FieldInfo.chromiumBrowser`): woken first, as for `@agent`
        // (only where it was off, counted with `@agent`'s wake), its focused element waited for as the tree is built, and
        // let go after the read. One rule tells both.
        let pageTree = AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface(app)
        if pageTree { PageContextReader.wake(pid: pid) }
        defer { if pageTree { PageContextReader.release(pid: pid) } }
        let deadline = ProcessInfo.processInfo.systemUptime + (pageTree ? wokenBudget : budget)
        PageContextReader.boundCalls()
        let application = AXUIElementCreateApplication(pid)
        // An Electron app tells nothing until its tree is woken: woken (once per process) and its focused element asked.
        let electron = wakesTree(app)
        let woken = electron ? FocusedField.element(in: app, chromium: true) : nil
        let focused = pageTree ? builtFocus(application, by: deadline)
            : woken ?? ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25)
        // The wake takes time, and the focus may move between the key and the read: secure input is asked again.
        guard !SecureInput.isOn, let focused else { throw FrontContextRefusal.privateField }
        switch passwordState(focused, by: deadline) {
        case false: break
        case true: throw FrontContextRefusal.passwordField
        case nil: throw FrontContextRefusal.privateField
        }
        var source: FrontContext.Source?
        if AppClass(app: app) == .chat {
            source = conversation(above: focused, app: app, deadline: deadline)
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
        // The walk takes time, and the focus may move during it: asked again before its text goes, as a page's is.
        if walked { _ = try PageContextReader.checkedFocus(application, expected: focused) }
        return context
    }

    /// Whether `element` is a password field (`true`), surely not one (`false`), or unknown (`nil`): its role and
    /// subrole read in 0.25 s at most each (`FrontWindowNodes.isPassword(role:subrole:)`).
    static func passwordState(_ element: AXUIElement, by deadline: TimeInterval = .infinity) -> Bool? {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return nil }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(0.25, left))))
        var role: CFTypeRef?, subrole: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        return FrontWindowNodes.isPassword(role: (roleRead, role), subrole: (subroleRead, subrole))
    }

    /// Whether `element` is surely no password field: one that can't be told is taken for one (0.7.7, revision 5).
    static func isNoPassword(_ element: AXUIElement, by deadline: TimeInterval = .infinity) -> Bool {
        passwordState(element, by: deadline) == false
    }

    // MARK: A chat app's conversation

    /// The messages above the focused field, as far as what goes (`ReplyContext.Limits.message`), and the conversation's
    /// name where the window shows one; nil where the field or what was read above it is no conversation's
    /// (`ConversationShape`: a search field, a toolbar's, an item in a list, too little to be a conversation's), or where
    /// none were read: nothing readable then, never the window's text (`FrontContextWays`). Its sides told only in a
    /// bubble chat app (`app`: `ConversationRows.isBubbleChat`).
    static func conversation(above focused: AXUIElement, app: String, deadline: TimeInterval) -> FrontContext.Source? {
        var walk = ConversationWalk(tree: AXTree(deadline: deadline), characters: ReplyContext.Limits.message,
                                    elements: PageContextReader.elementLimit)
        walk.tellsSides = ConversationRows.isBubbleChat(app)
        let source = walk.source(above: focused)
        // Which rule, never what was read: how often a busy app leaves a read without an answer, measured in real apps.
        if let refusal = walk.refusal { log.notice("front context: no conversation taken (\(refusal.rawValue, privacy: .public))") }
        if walk.cutShort { log.notice("front context: a read not answered in time cut the conversation's read short") }
        return source
    }

    // MARK: A woken page tree's page

    /// The focused element of an app (`application`) whose page tree is being woken (`PageContextReader.wake`: a Chromium
    /// browser, a web view host): a window, group or web area may have focus until the app reports the field. Wait for
    /// the field itself so a container's role can never stand in for its password check; a content-editable editor is one
    /// too, of any role, where it tells it is edited (`FrontWindowNodes.isFocusedField`, `isEdited`).
    static func builtFocus(_ application: AXUIElement, by deadline: TimeInterval) -> AXUIElement? {
        while true {
            guard !SecureInput.isOn else { return nil }
            if let focused = ConversationReader.element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.25),
               let role = ConversationReader.string(focused, kAXRoleAttribute, by: deadline, perCall: 0.25) {
                let subrole = ConversationReader.string(focused, kAXSubroleAttribute, by: deadline, perCall: 0.25)
                if FrontWindowNodes.isFocusedField(role: role, subrole: subrole, editable: isEdited(focused, by: deadline)) { return focused }
            }
            guard ProcessInfo.processInfo.systemUptime + 0.1 < deadline else { return nil }
            // The reader's own thread, never the main one (`SessionTasks.readFront` runs it off the pool).
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    /// Whether `element` tells it is edited: an editable ancestor (`AXEditableAncestor`, a content-editable's), a value
    /// that can be set, or a selected text range. A quarter of a second at most per call.
    static func isEdited(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        if ConversationReader.element(element, "AXEditableAncestor", by: deadline, perCall: 0.25) != nil { return true }
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue {
            return true
        }
        return ConversationReader.selectsText(element, by: deadline)
    }

    // MARK: Finder's selection

    /// The items selected in Finder's focused window: their names, their paths (the item's own address, else the window's
    /// folder and the name, where that file is there), and a plain-text file's first characters, as many as go. A file on
    /// a volume that isn't this Mac's (a network share) is never looked at or read, whose wait no deadline bounds: its
    /// name, and its address where Finder tells it (0.7.7, revision 5).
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

    /// The selected rows or children of the first list in `window` (breadth first) that has some.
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

    /// An item's name: its file name, title or value, else the first text in it (a list's row: its name cell's field).
    private static func itemName(_ item: AXUIElement, deadline: TimeInterval) -> String? {
        if let name = ["AXFilename", kAXTitleAttribute, kAXValueAttribute]
            .lazy.compactMap({ ConversationReader.string(item, $0, by: deadline) }).first { return name }
        for child in ConversationReader.children(item, by: deadline) {
            if let name = itemName(child, deadline: deadline) { return name }
        }
        return nil
    }

    /// An item's own address (`kAXURLAttribute`), on it or on what is in it (a row's cells), where Finder tells it.
    private static func itemURL(_ item: AXUIElement, deadline: TimeInterval, depth: Int = 0) -> URL? {
        if let url = ConversationReader.string(item, kAXURLAttribute, by: deadline).flatMap(URL.init(string:)), url.isFileURL {
            return url
        }
        guard depth < 3 else { return nil }
        return ConversationReader.children(item, by: deadline).lazy.compactMap { itemURL($0, deadline: deadline, depth: depth + 1) }.first
    }
}
