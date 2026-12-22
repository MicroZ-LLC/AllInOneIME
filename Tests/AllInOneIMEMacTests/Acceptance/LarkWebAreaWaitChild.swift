enum LarkWebAreaWaitChild {
    static let stubs = #"""

void aio_ax_hook(const char *element, const char *attribute, const char *toElement, const char *toAttribute, const char *toValue) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_hook_element = aio_cf(element);
    aio_hook_attribute = aio_cf(attribute);
    aio_hook_to_element = aio_cf(toElement);
    aio_hook_to_attribute = aio_cf(toAttribute);
    aio_hook_to_value = aio_cf(toValue);
    aio_hook_armed = 1;
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_hook_list(const char *element, const char *attribute, const char *toElement, const char *toAttribute, const char *names) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFStringRef all = CFStringCreateWithCString(NULL, names, kCFStringEncodingUTF8);
    CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, all, CFSTR("\n"));
    for (CFIndex i = 0; i < CFArrayGetCount(parts); i++) {
        CFStringRef part = CFArrayGetValueAtIndex(parts, i);
        if (CFStringGetLength(part) > 0) CFArrayAppendValue(list, part);
    }
    aio_hook_element = aio_cf(element);
    aio_hook_attribute = aio_cf(attribute);
    aio_hook_to_element = aio_cf(toElement);
    aio_hook_to_attribute = aio_cf(toAttribute);
    aio_hook_to_value = list;
    aio_hook_armed = 1;
    CFRelease(parts); CFRelease(all);
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_nth(const char *element, const char *attribute, int n) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_nth_element = aio_cf(element);
    aio_nth_attribute = aio_cf(attribute);
    aio_nth_sets = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    aio_nth_left = n;
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_nth_set(const char *element, const char *attribute, const char *value) {
    pthread_mutex_lock(&aio_lock);
    CFStringRef e = aio_cf(element), a = aio_cf(attribute), key = aio_key(e, a);
    if (value[0] == '#') {
        int times = atoi(value + 1);
        CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &times);
        CFDictionarySetValue(aio_nth_sets, key, number);
        CFRelease(number);
    } else if (value[0] == '~') {
        CFDictionarySetValue(aio_nth_sets, key, kCFNull);
    } else if (value[0] == '!') {
        CFDictionarySetValue(aio_nth_sets, key, value[1] == '1' ? kCFBooleanTrue : kCFBooleanFalse);
    } else if (value[0] == '@') {
        CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFStringRef all = CFStringCreateWithCString(NULL, value + 1, kCFStringEncodingUTF8);
        CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, all, CFSTR(","));
        for (CFIndex i = 0; i < CFArrayGetCount(parts); i++) CFArrayAppendValue(list, CFArrayGetValueAtIndex(parts, i));
        CFDictionarySetValue(aio_nth_sets, key, list);
        CFRelease(parts); CFRelease(all); CFRelease(list);
    } else if (value[0] == '^') {
        double x = 0, y = 0;
        sscanf(value + 1, "%lf,%lf", &x, &y);
        CGPoint origin = CGPointMake(x, y);
        AXValueRef position = AXValueCreate(kAXValueTypeCGPoint, &origin);
        CFDictionarySetValue(aio_nth_sets, key, position);
        CFRelease(position);
    } else {
        CFStringRef text = aio_cf(value);
        CFDictionarySetValue(aio_nth_sets, key, text);
        CFRelease(text);
    }
    CFRelease(key); CFRelease(e); CFRelease(a);
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_hook_bool(const char *element, const char *attribute, const char *toElement, const char *toAttribute, int on) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_hook_element = aio_cf(element);
    aio_hook_attribute = aio_cf(attribute);
    aio_hook_to_element = aio_cf(toElement);
    aio_hook_to_attribute = aio_cf(toAttribute);
    aio_hook_to_value = on ? kCFBooleanTrue : kCFBooleanFalse;
    aio_hook_armed = 0;
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_hook_text(const char *element, const char *attribute, const char *toElement, const char *toAttribute, const char *value) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_hook_element = aio_cf(element);
    aio_hook_attribute = aio_cf(attribute);
    aio_hook_to_element = aio_cf(toElement);
    aio_hook_to_attribute = aio_cf(toAttribute);
    aio_hook_to_value = aio_cf(value);
    aio_hook_armed = 0;
    pthread_mutex_unlock(&aio_lock);
}

static CFTypeRef aio_toggle_element, aio_toggle_target;
static CFArrayRef aio_toggle_lists[2];
static int aio_toggle_seen = 0, aio_toggle_every = 0, aio_toggle_left = 0, aio_toggle_state = 0;

static void aio_toggle_copied(CFTypeRef element, CFTypeRef attribute) {
    if (aio_toggle_left <= 0 || !element || !attribute) return;
    if (!CFEqual(element, aio_toggle_element) || !CFEqual(attribute, CFSTR("AXValue"))) return;
    if (++aio_toggle_seen % aio_toggle_every != 0) return;
    aio_toggle_state ^= 1;
    aio_toggle_left--;
    CFStringRef key = aio_key(aio_toggle_target, CFSTR("AXChildren"));
    CFDictionarySetValue(aio_values, key, aio_toggle_lists[aio_toggle_state]);
    CFRelease(key);
}

static CFArrayRef aio_names(const char *joined) {
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFStringRef all = CFStringCreateWithCString(NULL, joined, kCFStringEncodingUTF8);
    CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, all, CFSTR(","));
    for (CFIndex i = 0; i < CFArrayGetCount(parts); i++) CFArrayAppendValue(list, CFArrayGetValueAtIndex(parts, i));
    CFRelease(parts); CFRelease(all);
    return list;
}

void aio_ax_toggle(const char *element, const char *target, const char *first, const char *second, int every, int times) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_toggle_element = aio_cf(element);
    aio_toggle_target = aio_cf(target);
    aio_toggle_lists[0] = aio_names(first);
    aio_toggle_lists[1] = aio_names(second);
    aio_toggle_every = every;
    aio_toggle_left = times;
    CFStringRef key = aio_key(aio_toggle_target, CFSTR("AXChildren"));
    CFDictionarySetValue(aio_values, key, aio_toggle_lists[0]);
    CFRelease(key);
    aio_after_copy = aio_toggle_copied;
    pthread_mutex_unlock(&aio_lock);
}

void aio_ax_fail(const char *element, const char *attribute, int times) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef e = aio_cf(element), a = aio_cf(attribute);
    CFStringRef key = aio_key(e, a);
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &times);
    CFDictionarySetValue(aio_failing, key, number);
    CFRelease(number); CFRelease(key); CFRelease(e); CFRelease(a);
    pthread_mutex_unlock(&aio_lock);
}
"""#

    static let source = #"""

@_silgen_name("aio_ax_hook") func wvHook(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ toElement: UnsafePointer<CChar>, _ toAttribute: UnsafePointer<CChar>, _ toValue: UnsafePointer<CChar>)

@_silgen_name("aio_ax_hook_list") func wvHookList(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ toElement: UnsafePointer<CChar>, _ toAttribute: UnsafePointer<CChar>, _ names: UnsafePointer<CChar>)

@_silgen_name("aio_ax_nth") func wvNth(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ times: Int32)

@_silgen_name("aio_ax_nth_set") func wvNthSet(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>)

@_silgen_name("aio_ax_hook_bool") func wvHookBool(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ toElement: UnsafePointer<CChar>, _ toAttribute: UnsafePointer<CChar>, _ on: Int32)

@_silgen_name("aio_ax_hook_text") func wvHookText(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ toElement: UnsafePointer<CChar>, _ toAttribute: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>)

@_silgen_name("aio_ax_toggle") func wvToggle(_ element: UnsafePointer<CChar>, _ target: UnsafePointer<CChar>, _ first: UnsafePointer<CChar>, _ second: UnsafePointer<CChar>, _ every: Int32, _ times: Int32)

@_silgen_name("aio_ax_fail") func wvFail(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ times: Int32)

func wvRunScript(app: String, steps: [[String]]) {
    let switched = "set|\(app)|AXEnhancedUserInterface|true|"
    let ordered = steps.sorted { (Double($0[1]) ?? 0) < (Double($1[1]) ?? 0) }
    Thread.detachNewThread {
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if let pointer = wvCalls() {
                let calls = String(cString: pointer)
                free(pointer)
                if calls.contains(switched) { break }
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        let start = Date()
        for step in ordered {
            let wait = start.addingTimeInterval(Double(step[1]) ?? 0).timeIntervalSinceNow
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
            switch step[0] {
            case "focus": wvPutString(app, "AXFocusedUIElement", step[2])
            case "blur": wvRemove(app, "AXFocusedUIElement")
            case "value": wvPutString(step[2], "AXValue", step[3])
            case "fail": wvFail(step[2], "AXValue", Int32(step[3]) ?? 1)
            case "put": wvPutString(step[2], step[3], step[4])
            case "failattr": wvFail(step[2], step[3], Int32(step[4]) ?? 1)
            case "axfocus": wvPutBool(step[2], "AXFocused", step[3] == "1" ? 1 : 0)
            case "children": wvPutList(step[2], "AXChildren", step[3].split(separator: ",").joined(separator: "\n"))
            default: break
            }
        }
    }
}

extension WV {
    static func holdProbe(_ app: String) -> DispatchSemaphore {
        let gate = DispatchSemaphore(value: 0)
        for _ in 0..<600 { DispatchQueue.global(qos: .userInitiated).async { gate.wait() } }
        pump(0.5)
        _ = AllInOneIMEInputController.chromiumApps.isChromium(app)
        pump(0.5)
        let branded = Mirror(reflecting: AllInOneIMEInputController.chromiumApps).children.first { $0.label == "branded" }?.value
        let probing = branded.flatMap { Mirror(reflecting: $0).children.first { $0.label == "probing" }?.value as? Set<String> }
        say("probeHeld", probing?.contains(app) ?? false)
        return gate
    }

    static func scripted(kind: String, tree encoded: String, script encodedScript: String) {
        guard let entry = treeApps[kind] else { fail("unknown tree kind \(kind)") }
        guard let data = Data(base64Encoded: encodedScript), let text = String(data: data, encoding: .utf8) else { fail("no script given") }
        let steps = text.split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map { $0 == "APP" ? appElement : String($0) } }
        let larkID = entry.id
        let made = bundle(kind, entry.frameworks)
        let unlisted = made.appendingPathComponent("Contents/Frameworks").path
        if kind == "lark-unlisted" { chmod(unlisted, 0) }
        defer { chmod(unlisted, 0o755) }
        tell(larkID, bundle: made)
        wvTrusted(1)
        let app = appElement
        wvPutBool(app, "AXEnhancedUserInterface", 0)
        wvPutString("sys", "AXFocusedApplication", app)
        _ = putLarkTree(larkNodes(encoded))
        if ["lark-unlisted", "lark-held"].contains(kind), let focus = steps.first(where: { $0.first == "focus" }) { wvPutString(app, "AXFocusedUIElement", focus[2]) }
        for step in steps where step.first == "hook" { wvHook(step[1], step[2], app, "AXFocusedUIElement", step[3]) }
        for step in steps where step.first == "hooklist" { wvHookList(step[1], step[2], step[3], "AXChildren", step[4].split(separator: ",").joined(separator: "\n")) }
        for step in steps where step.first == "hooktext" { wvHookText(step[1], step[2], step[3], step[4], step[5]) }
        for step in steps where step.first == "hookbool" { wvHookBool(step[1], step[2], step[3], step[4], step[5] == "1" ? 1 : 0) }
        for step in steps where step.first == "toggle" { wvToggle(step[1], step[2], step[3], step[4], Int32(step[5]) ?? 3, Int32(step[6]) ?? 1) }
        for step in steps where step.first == "nth" {
            wvNth(step[1], step[2], Int32(step[3]) ?? 1)
            for at in stride(from: 4, to: step.count - 2, by: 3) { wvNthSet(step[at], step[at + 1], step[at + 2]) }
        }
        wvRunScript(app: app, steps: steps.filter { !["hook", "hooklist", "nth", "hookbool", "hooktext", "toggle"].contains($0.first ?? "") })
        make()
        guard let reader = controller.services.frontContext?(larkID) else { fail("no reader of the window in front for \(larkID)") }
        let outcome = WVBox<String>(), contents = WVBox<String>(), took = WVBox<Double>()
        let gate = kind == "lark-held" ? holdProbe(larkID) : nil
        let start: (@escaping @Sendable () -> Void) -> Void = gate == nil
            ? { DispatchQueue.global(qos: .userInitiated).async(execute: $0) } : { Thread.detachNewThread($0) }
        start {
            let started = ProcessInfo.processInfo.systemUptime
            do {
                let context = try reader()
                contents.value = context?.text(limit: 8000) ?? ""
                outcome.value = context == nil ? "nothing" : "read"
            } catch {
                outcome.value = "refused: \(error)"
            }
            took.value = ProcessInfo.processInfo.systemUptime - started
        }
        if let gate {
            pump(1.5)
            for _ in 0..<1000 { gate.signal() }
        }
        pump(15) { outcome.value != nil && took.value != nil }
        pump(0.8)
        sayKind(larkID)
        say("front", outcome.value ?? "not done in 15 s")
        say("frontText", contents.value ?? "")
        say("frontSeconds", took.value ?? 15)
        sayCalls(since: 0)
    }
}

"""#
}
