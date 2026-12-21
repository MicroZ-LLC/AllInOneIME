import AllInOneIMETestSupport
import Foundation

enum ObsidianChild {
    struct Failure: Error, CustomStringConvertible { var description: String }
    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "\n") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("obsidian-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 90 s:\n\(output())")
        }
        let status = process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") where line.hasPrefix("KV\t") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            values[String(parts[1])] = Data(base64Encoded: String(parts[2])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        guard status == 0, values["FAIL"] == nil else {
            throw Failure(description: "the child (\(way)) failed (\(status)): \(values["FAIL"] ?? "")\n\(output())")
        }
        guard !values.isEmpty else { throw Failure(description: "the child (\(way)) told nothing:\n\(output())") }
        return Report(values: values)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("obsidian-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubFile = scratch.appendingPathComponent("Stubs.c"), stubObject = scratch.appendingPathComponent("Stubs.o")
        try stubs.write(to: stubFile, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", "-w", stubFile.path, "-o", stubObject.path]
        let clangLog = scratch.appendingPathComponent("clang.log")
        fm.createFile(atPath: clangLog.path, contents: nil)
        let clangHandle = try FileHandle(forWritingTo: clangLog)
        defer { try? clangHandle.close() }
        (clang.standardOutput, clang.standardError) = (clangHandle, clangHandle)
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else {
            throw Failure(description: "compiling the C stand-ins failed:\n\((try? String(contentsOf: clangLog, encoding: .utf8)) ?? "")")
        }
        let executable = scratch.appendingPathComponent("obsidian")
        let result = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                                extraObjects: [stubObject.path], executable: executable, timeout: 900)
        guard result.status == 0 else {
            let errors = result.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? result.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    static let stubs = #"""
#include <ApplicationServices/ApplicationServices.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

// Accessibility as the child sets it (see ObsidianAcceptanceHarness.swift). Elements are CFStrings.
static pthread_mutex_t aio_lock = PTHREAD_MUTEX_INITIALIZER;
static int aio_trusted = 1;
static CFMutableDictionaryRef aio_values;    // "element\tattribute" -> value
static CFMutableDictionaryRef aio_sleeping;  // app element -> CFNumber: seconds from the wake to awake (< 0: never)
static CFMutableDictionaryRef aio_awake_at;  // app element -> CFNumber: the uptime it is awake from
static CFMutableSetRef aio_manual;           // app elements AXManualAccessibility was set true on
static CFMutableArrayRef aio_calls;          // "kind|element|attribute|value|main or off"
static CFTypeRef aio_hook_element, aio_hook_attribute, aio_hook_to_element, aio_hook_to_attribute, aio_hook_to_value;
static CFMutableDictionaryRef aio_failing;   // "element\tattribute" -> CFNumber: copies still to fail with CannotComplete (< 0: all)
static int aio_hook_armed = 0;               // off unless a test arms it: the first copy of one attribute moves another
static CFTypeRef aio_nth_element, aio_nth_attribute;
static CFMutableDictionaryRef aio_nth_sets; static int aio_nth_left = 0;
void (*aio_after_copy)(CFTypeRef, CFTypeRef) = NULL;
static void aio_nth_apply(const void *key, const void *value, void *context) {
    if (CFGetTypeID(value) == CFNumberGetTypeID()) CFDictionarySetValue(aio_failing, key, value);
    else if (CFEqual(key, CFSTR("hook\tarm"))) aio_hook_armed = 1;
    else if (CFGetTypeID(value) == CFNullGetTypeID()) CFDictionaryRemoveValue(aio_values, key);
    else CFDictionarySetValue(aio_values, key, value);
}

static double aio_now(void) { return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }

static void aio_init(void) {
    if (aio_values) return;
    aio_values = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    aio_sleeping = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    aio_awake_at = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    aio_manual = CFSetCreateMutable(NULL, 0, &kCFTypeSetCallBacks);
    aio_calls = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    aio_failing = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

static CFStringRef aio_cf(const char *s) { return CFStringCreateWithCString(NULL, s, kCFStringEncodingUTF8); }

static CFStringRef aio_key(CFTypeRef element, CFStringRef attribute) {
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("%@\t%@"), element, attribute);
}

// Under the lock: this copy fails while the element's attribute has failures left.
static int aio_fails(CFTypeRef element, CFStringRef attribute) {
    CFStringRef key = aio_key(element, attribute);
    CFNumberRef left = CFDictionaryGetValue(aio_failing, key);
    int count = 0;
    if (left) CFNumberGetValue(left, kCFNumberIntType, &count);
    if (count > 0) {
        int next = count - 1;
        CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &next);
        CFDictionarySetValue(aio_failing, key, number);
        CFRelease(number);
    }
    CFRelease(key);
    return count != 0;
}

static CFStringRef aio_describe(CFTypeRef value) {
    if (!value) return CFStringCreateCopy(NULL, CFSTR(""));
    if (CFGetTypeID(value) == CFBooleanGetTypeID()) return CFStringCreateCopy(NULL, CFBooleanGetValue(value) ? CFSTR("true") : CFSTR("false"));
    if (CFGetTypeID(value) == CFStringGetTypeID()) return CFStringCreateCopy(NULL, value);
    return CFCopyDescription(value);
}

// Under the lock.
static void aio_record(const char *kind, CFTypeRef element, CFStringRef attribute, CFTypeRef value) {
    CFStringRef described = aio_describe(value);
    CFStringRef line = CFStringCreateWithFormat(NULL, NULL, CFSTR("%s|%@|%@|%@|%s"), kind, element ? element : CFSTR("-"),
                                                attribute ? attribute : CFSTR("-"), described, pthread_main_np() ? "main" : "off");
    CFArrayAppendValue(aio_calls, line);
    CFRelease(line);
    CFRelease(described);
}

// Under the lock: an app's element that sleeps and isn't awake (yet).
static int aio_asleep(CFTypeRef element) {
    if (!element || !CFDictionaryContainsKey(aio_sleeping, element)) return 0;
    CFNumberRef at = CFDictionaryGetValue(aio_awake_at, element);
    if (!at) return 1;
    double when = 0;
    CFNumberGetValue(at, kCFNumberDoubleType, &when);
    return aio_now() < when;
}

void aio_ax_put_value(const char *element, const char *attribute, CFTypeRef value) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef e = aio_cf(element), a = aio_cf(attribute);
    CFStringRef key = aio_key(e, a);
    if (value) CFDictionarySetValue(aio_values, key, value); else CFDictionaryRemoveValue(aio_values, key);
    CFRelease(key); CFRelease(e); CFRelease(a);
    pthread_mutex_unlock(&aio_lock);
}
void aio_ax_put_string(const char *element, const char *attribute, const char *value) {
    CFStringRef v = aio_cf(value);
    aio_ax_put_value(element, attribute, v);
    CFRelease(v);
}
void aio_ax_put_range(const char *element, const char *attribute, long location, long length) {
    CFRange range = CFRangeMake(location, length);
    AXValueRef v = AXValueCreate(kAXValueTypeCFRange, &range);
    aio_ax_put_value(element, attribute, v);
    CFRelease(v);
}
void aio_ax_put_pid(const char *element, int pid) {
    CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &pid);
    aio_ax_put_value(element, "__pid", v);
    CFRelease(v);
}
void aio_ax_remove(const char *element, const char *attribute) { aio_ax_put_value(element, attribute, NULL); }
void aio_ax_sleeps(const char *app, double wakeAfter) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef e = aio_cf(app);
    CFNumberRef v = CFNumberCreate(NULL, kCFNumberDoubleType, &wakeAfter);
    CFDictionarySetValue(aio_sleeping, e, v);
    CFDictionaryRemoveValue(aio_awake_at, e);
    CFRelease(v); CFRelease(e);
    pthread_mutex_unlock(&aio_lock);
}
void aio_ax_trusted(int on) { aio_trusted = on; }
// Every call so far, a line each (malloc'd: the caller frees it).
char *aio_ax_calls(void) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef joined = CFStringCreateByCombiningStrings(NULL, aio_calls, CFSTR("\n"));
    pthread_mutex_unlock(&aio_lock);
    CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(joined), kCFStringEncodingUTF8) + 1;
    char *out = malloc(size);
    if (!CFStringGetCString(joined, out, size, kCFStringEncodingUTF8)) out[0] = 0;
    CFRelease(joined);
    return out;
}

Boolean AXIsProcessTrusted(void) { return aio_trusted ? 1 : 0; }
Boolean AXIsProcessTrustedWithOptions(CFDictionaryRef options) { return aio_trusted ? 1 : 0; }
Boolean IsSecureEventInputEnabled(void) { return 0; }

CFTypeID AXUIElementGetTypeID(void) { return CFStringGetTypeID(); }
AXUIElementRef AXUIElementCreateSystemWide(void) { return (AXUIElementRef)CFStringCreateCopy(NULL, CFSTR("sys")); }
AXUIElementRef AXUIElementCreateApplication(pid_t pid) {
    return (AXUIElementRef)CFStringCreateWithFormat(NULL, NULL, CFSTR("app:%d"), pid);
}
AXError AXUIElementSetMessagingTimeout(AXUIElementRef element, float timeoutInSeconds) { return kAXErrorSuccess; }

AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {
    if (value) *value = NULL;
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_record("copy", element, attribute, NULL);
    AXError result = kAXErrorNoValue;
    if (!aio_trusted) {
        result = kAXErrorAPIDisabled;
    } else if (attribute && aio_fails(element, attribute)) {
        result = kAXErrorCannotComplete;
    } else if (attribute && CFEqual(attribute, CFSTR("AXManualAccessibility")) && CFDictionaryContainsKey(aio_sleeping, element)) {
        if (value) *value = CFRetain(CFSetContainsValue(aio_manual, element) ? kCFBooleanTrue : kCFBooleanFalse);
        result = kAXErrorSuccess;
    } else if (!aio_asleep(element)) {
        CFStringRef key = aio_key(element, attribute);
        CFTypeRef found = CFDictionaryGetValue(aio_values, key);
        CFRelease(key);
        if (found) {
            if (value) *value = CFRetain(found);
            result = kAXErrorSuccess;
        }
    }
    if (aio_nth_left > 0 && element && attribute && CFEqual(element, aio_nth_element) && CFEqual(attribute, aio_nth_attribute)
        && --aio_nth_left == 0) CFDictionaryApplyFunction(aio_nth_sets, aio_nth_apply, NULL);
    if (aio_after_copy) aio_after_copy(element, attribute);
    if (aio_hook_armed && element && attribute && CFEqual(element, aio_hook_element) && CFEqual(attribute, aio_hook_attribute)) {
        aio_hook_armed = 0;
        CFStringRef moved = aio_key(aio_hook_to_element, aio_hook_to_attribute);
        CFDictionarySetValue(aio_values, moved, aio_hook_to_value);
        CFRelease(moved);
    }
    pthread_mutex_unlock(&aio_lock);
    return result;
}

AXError AXUIElementSetAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef value) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_record("set", element, attribute, value);
    AXError result = kAXErrorSuccess;
    if (!aio_trusted) {
        result = kAXErrorAPIDisabled;
    } else if (attribute && CFEqual(attribute, CFSTR("AXManualAccessibility")) && value
               && CFGetTypeID(value) == CFBooleanGetTypeID() && CFBooleanGetValue(value)) {
        CFSetAddValue(aio_manual, element);
        CFNumberRef after = CFDictionaryGetValue(aio_sleeping, element);
        if (after && !CFDictionaryContainsKey(aio_awake_at, element)) {
            double seconds = 0;
            CFNumberGetValue(after, kCFNumberDoubleType, &seconds);
            if (seconds >= 0) {
                double at = aio_now() + seconds;
                CFNumberRef when = CFNumberCreate(NULL, kCFNumberDoubleType, &at);
                CFDictionarySetValue(aio_awake_at, element, when);
                CFRelease(when);
            }
        }
    }
    pthread_mutex_unlock(&aio_lock);
    return result;
}

AXError AXUIElementGetPid(AXUIElementRef element, pid_t *pid) {
    if (!element || !pid || CFGetTypeID(element) != CFStringGetTypeID()) return kAXErrorIllegalArgument;
    char name[256];
    if (!CFStringGetCString((CFStringRef)element, name, sizeof name, kCFStringEncodingUTF8)) return kAXErrorIllegalArgument;
    if (strncmp(name, "app:", 4) == 0) { *pid = atoi(name + 4); return kAXErrorSuccess; }
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef key = aio_key(element, CFSTR("__pid"));
    CFNumberRef found = CFDictionaryGetValue(aio_values, key);
    CFRelease(key);
    int told = 0;
    AXError result = found && CFNumberGetValue(found, kCFNumberIntType, &told) ? kAXErrorSuccess : kAXErrorInvalidUIElement;
    pthread_mutex_unlock(&aio_lock);
    if (result == kAXErrorSuccess) *pid = told;
    return result;
}

AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef parameter, CFTypeRef *result) {
    if (result) *result = NULL;
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_record("param", element, attribute, NULL);
    pthread_mutex_unlock(&aio_lock);
    return kAXErrorParameterizedAttributeUnsupported;
}
AXError AXUIElementCopyMultipleAttributeValues(AXUIElementRef element, CFArrayRef attributes, AXCopyMultipleAttributeOptions options, CFArrayRef *values) {
    if (values) *values = NULL;
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_record("multiple", element, NULL, NULL);
    pthread_mutex_unlock(&aio_lock);
    return kAXErrorNoValue;
}
AXError AXUIElementCopyElementAtPosition(AXUIElementRef application, float x, float y, AXUIElementRef *element) {
    if (element) *element = NULL;
    return kAXErrorNoValue;
}
AXError AXUIElementCopyAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    if (names) *names = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    return kAXErrorSuccess;
}
AXError AXUIElementCopyParameterizedAttributeNames(AXUIElementRef element, CFArrayRef *names) {
    if (names) *names = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    return kAXErrorSuccess;
}
AXError AXUIElementIsAttributeSettable(AXUIElementRef element, CFStringRef attribute, Boolean *settable) {
    if (settable) *settable = 1;
    return kAXErrorSuccess;
}
AXError AXUIElementGetAttributeValueCount(AXUIElementRef element, CFStringRef attribute, CFIndex *count) {
    if (count) *count = 0;
    return kAXErrorNoValue;
}
AXError AXUIElementCopyAttributeValues(AXUIElementRef element, CFStringRef attribute, CFIndex index, CFIndex maxValues, CFArrayRef *values) {
    if (values) *values = NULL;
    return kAXErrorNoValue;
}
AXError AXUIElementCopyActionNames(AXUIElementRef element, CFArrayRef *names) {
    if (names) *names = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    return kAXErrorSuccess;
}
AXError AXUIElementPerformAction(AXUIElementRef element, CFStringRef action) {
    pthread_mutex_lock(&aio_lock);
    aio_init();
    aio_record("action", element, action, NULL);
    pthread_mutex_unlock(&aio_lock);
    return kAXErrorSuccess;
}
// No observer: an app's notifications aren't the stand-ins' to send.
AXError AXObserverCreate(pid_t application, AXObserverCallback callback, AXObserverRef *outObserver) {
    if (outObserver) *outObserver = NULL;
    return kAXErrorCannotComplete;
}
AXError AXObserverCreateWithInfoCallback(pid_t application, AXObserverCallbackWithInfo callback, AXObserverRef *outObserver) {
    if (outObserver) *outObserver = NULL;
    return kAXErrorCannotComplete;
}
AXError AXObserverAddNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification, void *refcon) {
    return kAXErrorCannotComplete;
}
AXError AXObserverRemoveNotification(AXObserverRef observer, AXUIElementRef element, CFStringRef notification) {
    return kAXErrorCannotComplete;
}

// No key posted, no key tap made.
void CGEventPost(CGEventTapLocation tap, CGEventRef event) {}
void CGEventPostToPid(pid_t pid, CGEventRef event) {}
void CGEventPostToPSN(void *processSerialNumber, CGEventRef event) {}
CFMachPortRef CGEventTapCreate(CGEventTapLocation tap, CGEventTapPlacement place, CGEventTapOptions options,
                               CGEventMask eventsOfInterest, CGEventTapCallBack callback, void *userInfo) { return NULL; }
"""#
}
