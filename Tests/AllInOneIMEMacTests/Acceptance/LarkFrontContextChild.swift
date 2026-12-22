enum LarkFrontContextChild {
    static let stubs = #"""

void aio_ax_put_list(const char *element, const char *attribute, const char *names) {
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFStringRef all = CFStringCreateWithCString(NULL, names, kCFStringEncodingUTF8);
    CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, all, CFSTR("\n"));
    for (CFIndex i = 0; i < CFArrayGetCount(parts); i++) {
        CFStringRef part = CFArrayGetValueAtIndex(parts, i);
        if (CFStringGetLength(part) > 0) CFArrayAppendValue(list, part);
    }
    aio_ax_put_value(element, attribute, list);
    CFRelease(parts); CFRelease(all); CFRelease(list);
}

void aio_ax_put_frame(const char *element, double x, double y, double width, double height) {
    CGPoint origin = CGPointMake(x, y);
    CGSize extent = CGSizeMake(width, height);
    AXValueRef position = AXValueCreate(kAXValueTypeCGPoint, &origin);
    AXValueRef size = AXValueCreate(kAXValueTypeCGSize, &extent);
    aio_ax_put_value(element, "AXPosition", position);
    aio_ax_put_value(element, "AXSize", size);
    CFRelease(position); CFRelease(size);
}
"""#

    static let source = #"""

@_silgen_name("aio_ax_put_list") func wvPutList(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ names: UnsafePointer<CChar>)

@_silgen_name("aio_ax_put_frame") func wvPutFrame(_ element: UnsafePointer<CChar>, _ x: Double, _ y: Double, _ width: Double, _ height: Double)

func wvTellFocusLater(app: String, field: String, after seconds: TimeInterval, then later: String = "") {
    let switched = "set|\(app)|AXEnhancedUserInterface|true|"
    Thread.detachNewThread {
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if let pointer = wvCalls() {
                let calls = String(cString: pointer)
                free(pointer)
                if calls.contains(switched) {
                    Thread.sleep(forTimeInterval: seconds)
                    wvPutString(app, "AXFocusedUIElement", field)
                    if !later.isEmpty {
                        Thread.sleep(forTimeInterval: 1.5)
                        wvPutString(app, "AXFocusedUIElement", later)
                    }
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }
}

extension WV {
    struct LarkNode {
        var depth: Int
        var role: String
        var subrole: String
        var value: String
        var focused: Bool
        var later: Bool
        var axFocused: Bool
        var frame: [Double]
    }

    nonisolated(unsafe) static var laterFocus = ""
    static let larkID = "com.larksuite.larkApp"
    static let larkFramework = "Lark Framework.framework/Versions/147.0.7727.149/Helpers/Lark Helper.app"

    static func larkNodes(_ encoded: String) -> [LarkNode] {
        guard let data = Data(base64Encoded: encoded), let text = String(data: data, encoding: .utf8) else { fail("no tree given") }
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 6, let depth = Int(parts[0]) else { fail("a tree line is not understood: \(line)") }
            return LarkNode(depth: depth, role: parts[1], subrole: parts[2], value: parts[3], focused: parts[4].contains("F"), later: parts[4].contains("G"), axFocused: parts[4].contains("A"),
                            frame: parts[5].split(separator: ",").compactMap { Double($0) })
        }
    }

    static func putLarkTree(_ nodes: [LarkNode]) -> String {
        let pid = dock.processIdentifier
        var parents: [Int?] = [], kids: [[Int]] = Array(repeating: [], count: nodes.count), stack: [Int] = []
        for (index, node) in nodes.enumerated() {
            while let last = stack.last, nodes[last].depth >= node.depth { stack.removeLast() }
            parents.append(stack.last)
            if let parent = stack.last { kids[parent].append(index) }
            stack.append(index)
        }
        var focused = ""
        for (index, node) in nodes.enumerated() {
            if node.later { laterFocus = "lark-\(index)" }
            let name = "lark-\(index)"
            wvPutPid(name, pid)
            wvPutString(name, "AXRole", node.role)
            if !node.subrole.isEmpty { wvPutString(name, "AXSubrole", node.subrole) }
            if node.value == "\u{1}" { wvPutString(name, "AXValue", "") } else if !node.value.isEmpty { wvPutString(name, "AXValue", node.value) }
            wvPutString(name, "AXParent", parents[index].map { "lark-\($0)" } ?? appElement)
            wvPutList(name, "AXChildren", kids[index].map { "lark-\($0)" }.joined(separator: "\n"))
            if node.axFocused { wvPutBool(name, "AXFocused", 1) }
            if node.frame.count == 4 { wvPutFrame(name, node.frame[0], node.frame[1], node.frame[2], node.frame[3]) }
            if node.focused { focused = name }
        }
        return focused
    }

    static func sayLarkTree(_ focused: String) {
        wvPutString(appElement, "AXFocusedUIElement", focused)
        let far = ProcessInfo.processInfo.systemUptime + 60
        let tree = AXTree(deadline: far)
        guard let web = ConversationReader.element(appElementRef, "AXFocusedUIElement", by: far) else {
            say("stubFocusedRole", "none")
            return
        }
        say("stubFocusedRole", ConversationReader.string(web, "AXRole", by: far) ?? "nil")
        var held: CFTypeRef?
        AXUIElementCopyAttributeValue(web, "AXFocused" as CFString, &held)
        say("stubFocusedHoldsFocus", "told(\((held as? Bool) ?? false))")
        say("stubFocusedChildren", tree.children(of: web).count)
        var chain: [String] = []
        var current = web
        while let parent = tree.parent(of: current), chain.count < 60 {
            chain.append(ConversationReader.string(parent, "AXRole", by: far) ?? "nil")
            current = parent
        }
        say("stubAncestors", chain.joined(separator: ","))
    }

    static func settledKind(_ app: String) {
        let known = AllInOneIMEInputController.chromiumApps
        pump(5) { known.isChromium(app) && (known.isElectron(app) || known.wakesWithEnhancedUserInterface(app) || controller.services.wakesTree(app)) }
        sayKind(app)
    }

    static var appElementRef: AXUIElement { AXUIElementCreateApplication(dock.processIdentifier) }

    static func wakes(_ kind: String) {
        let apps: [String: (id: String, frameworks: [String]?)] = [
            "lark": (larkID, [larkFramework]), "teams": ("com.microsoft.teams2", ["MSWebView2.framework"]),
            "electron": ("com.hnc.discord", ["Electron Framework.framework", "Squirrel.framework"]),
            "native": ("com.example.native", []), "chrome": ("com.google.Chrome", nil),
        ]
        guard let entry = apps[kind] else { fail("unknown wakes kind \(kind)") }
        tell(entry.id, bundle: entry.frameworks.map { bundle(kind, $0) })
        standIns()
        make()
        if kind != "native" { settledKind(entry.id) }
        if kind == "lark" { pump(5) { controller.services.wakesTree(entry.id) } }
        say("wakesTree", controller.services.wakesTree(entry.id))
    }

    static func coldWakes(_ kind: String) {
        let apps: [String: (id: String, frameworks: [String])] = [
            "lark": (larkID, [larkFramework]), "unlisted": (larkID, [larkFramework]),
            "native": ("com.apple.MobileSMS", ["Foo Framework.framework/Versions/147.0.7727.149/Resources"]),
        ]
        guard let entry = apps[kind] else { fail("unknown coldwakes kind \(kind)") }
        let made = bundle("cold-\(kind)", entry.frameworks)
        let listed = made.appendingPathComponent("Contents/Frameworks").path
        if kind == "unlisted" { chmod(listed, 0) }
        defer { chmod(listed, 0o755) }
        tell(entry.id, bundle: made)
        standIns()
        make()
        let gate = DispatchSemaphore(value: 0)
        for _ in 0..<600 { DispatchQueue.global(qos: .userInitiated).async { gate.wait() } }
        pump(0.5)
        say("coldWakesTree", controller.services.wakesTree(entry.id))
        for _ in 0..<1000 { gate.signal() }
        pump(2)
        if kind == "lark" { pump(5) { controller.services.wakesTree(entry.id) } }
        say("settledWakesTree", controller.services.wakesTree(entry.id))
    }

    static func lark(_ encoded: String) { tree(kind: "lark", encoded) }

    static let treeApps: [String: (id: String, frameworks: [String])] = [
        "lark": (larkID, [larkFramework]),
        "lark-unlisted": (larkID, [larkFramework]),
        "lark-held": (larkID, [larkFramework]),
        "teams": ("com.microsoft.teams2", ["MSWebView2.framework"]),
        "electron": ("com.hnc.discord", ["Electron Framework.framework", "Squirrel.framework"]),
    ]

    static func tree(kind: String, _ encoded: String) {
        guard let entry = treeApps[kind] else { fail("unknown tree kind \(kind)") }
        let larkID = entry.id
        let nodes = larkNodes(encoded)
        tell(larkID, bundle: bundle(kind, entry.frameworks))
        wvTrusted(1)
        let app = appElement
        wvPutBool(app, "AXEnhancedUserInterface", 0)
        wvPutString("sys", "AXFocusedApplication", app)
        let focused = putLarkTree(nodes)
        if kind == "electron" {
            wvPutString(app, "AXFocusedUIElement", focused)
        } else {
            wvTellFocusLater(app: app, field: focused, after: 0.3, then: laterFocus)
        }
        make()
        guard let reader = controller.services.frontContext?(larkID) else { fail("no reader of the window in front for \(larkID)") }
        let outcome = WVBox<String>(), text = WVBox<String>(), took = WVBox<Double>()
        DispatchQueue.global(qos: .userInitiated).async {
            let started = ProcessInfo.processInfo.systemUptime
            do {
                let context = try reader()
                text.value = context?.text(limit: 8000) ?? ""
                outcome.value = context == nil ? "nothing" : "read"
            } catch {
                outcome.value = "refused: \(error)"
            }
            took.value = ProcessInfo.processInfo.systemUptime - started
        }
        pump(15) { outcome.value != nil && took.value != nil }
        pump(0.8)
        sayKind(larkID)
        say("front", outcome.value ?? "not done in 15 s")
        say("frontText", text.value ?? "")
        say("frontSeconds", took.value ?? 15)
        sayCalls(since: 0)
        pump(0.3)
        sayLarkTree(focused)
    }
}

"""#
}
