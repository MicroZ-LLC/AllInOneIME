import AllInOneIMETestSupport
import Foundation

// The child of ShellCoreRound079BeforeRunReadTests and ShellCoreRound079WokenSelectionPasswordTests (one compile for
// both): the input method's own controller, as shipped (Sources/AllInOneIME compiled with main.swift's dispatch replaced
// by `swift` below, as the Obsidian and web view suites do it), its keys pressed through `handle(_:client:)` into a field
// of the child's own (`L2Field`), and Accessibility answered by ObsidianChild's C stand-ins (ObsidianAcceptanceHarness.swift:
// every call recorded with whether it was made on the main thread, nothing reaches a real app), with three additions of
// this file's (`extraStubs`): an error a copy of an element's attribute answers (a subrole read that gets no answer in
// time), the first text read of an element made slow (`l2_slow`: whether a key waits for it), and the string for a range
// of an element (`AXStringForRange`, `AXAttributedStringForRange`, from its `AXValue`).
//
// The app typed in is told to run in the Dock's process (`+[NSRunningApplication runningApplicationsWithBundleIdentifier:]`,
// as WebViewApps079SelectionChild does it): the input method finds a process for it (`FocusedField.process(of:)`), and
// the stand-ins name that process's application element "app:<pid>". Nothing is asked of the Dock itself. Where a kind of
// app is wanted (an Electron app, a web view host), that process's bundle is told as one made up in the child's home with
// the frameworks of that kind (`-bundleURL`). Nothing is typed into another app, nothing is sent anywhere.
//
// The implementer never edits this file (AGENTS.md rule 11).
enum ShellCoreRound079Child {
    struct Failure: Error, CustomStringConvertible { var description: String }

    /// What a run said ("KV <key> <base64>" lines).
    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        func int(_ key: String) -> Int? { values[key].flatMap { Int($0) } }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "\n") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way` (`before:<control|start|answered|slow|direct|password>`,
    /// `select:<electron|webview>:<known|unknown>`).
    static func run(_ way: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("shell079-lane2-home-\(UUID().uuidString)", isDirectory: true)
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

    /// Sources/AllInOneIME with main.swift's dispatch replaced by `swift`, and the C stand-ins (ObsidianChild's, with
    /// `extraStubs`) linked in ahead of the system's Accessibility.
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("shell079-lane2-child-\(UUID().uuidString)", isDirectory: true)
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
        try stubs().write(to: stubFile, atomically: true, encoding: .utf8)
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
        let executable = scratch.appendingPathComponent("shell079-lane2")
        let result = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                                extraObjects: [stubObject.path], executable: executable, timeout: 900)
        guard result.status == 0 else {
            let errors = result.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? result.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    /// ObsidianChild's stand-ins, their copy of an attribute and of a parameterized attribute renamed (static) so that
    /// `extraStubs` wraps them.
    static func stubs() throws -> String {
        let renames = [
            ("AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {",
             "static AXError aio_copy_value(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {"),
            ("AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef parameter, CFTypeRef *result) {",
             "static AXError aio_copy_parameterized(AXUIElementRef element, CFStringRef attribute, CFTypeRef parameter, CFTypeRef *result) {"),
        ]
        var stubs = ObsidianChild.stubs
        for (from, to) in renames {
            guard stubs.components(separatedBy: from).count == 2 else {
                throw Failure(description: "ObsidianChild.stubs no longer has `\(from)` once: this child's wrapper needs it")
            }
            stubs = stubs.replacingOccurrences(of: from, with: to)
        }
        return stubs + extraStubs
    }

    /// What this child adds to ObsidianChild's stand-ins (appended to the same file: its statics are in reach).
    static let extraStubs = #"""

// ShellCoreRound079Child's additions: the copy of an attribute and of a parameterized attribute wrapped.
static CFMutableDictionaryRef l2_errors;   // "element\tattribute" -> CFNumber: the AXError its copy answers
static CFStringRef l2_slow_element;        // the element whose next text read waits l2_slow_seconds, once
static double l2_slow_seconds;

// Whether `attribute` reads an element's text or where its caret is.
static int l2_is_text(CFStringRef attribute) {
    static const char *names[] = {"AXValue", "AXSelectedText", "AXSelectedTextRange", "AXNumberOfCharacters",
                                  "AXStringForRange", "AXAttributedStringForRange", "AXVisibleCharacterRange",
                                  "AXInsertionPointLineNumber"};
    if (!attribute) return 0;
    for (unsigned i = 0; i < sizeof names / sizeof names[0]; i++) {
        CFStringRef name = CFStringCreateWithCString(NULL, names[i], kCFStringEncodingUTF8);
        int same = CFEqual(attribute, name);
        CFRelease(name);
        if (same) return 1;
    }
    return 0;
}

// Waits where `element` is the slow one and `attribute` reads its text, once; outside the lock, so every other call
// (another thread's, the main thread's) goes on meanwhile.
static void l2_wait_if_slow(CFTypeRef element, CFStringRef attribute) {
    double wait = 0;
    pthread_mutex_lock(&aio_lock);
    if (l2_slow_element && element && CFEqual(element, l2_slow_element) && l2_is_text(attribute)) {
        wait = l2_slow_seconds;
        CFRelease(l2_slow_element);
        l2_slow_element = NULL;
    }
    pthread_mutex_unlock(&aio_lock);
    if (wait > 0) usleep((useconds_t)(wait * 1e6));
}

void l2_slow(const char *element, double seconds) {
    pthread_mutex_lock(&aio_lock);
    if (l2_slow_element) CFRelease(l2_slow_element);
    l2_slow_element = aio_cf(element);
    l2_slow_seconds = seconds;
    pthread_mutex_unlock(&aio_lock);
}

void l2_put_number(const char *element, const char *attribute, long number) {
    CFNumberRef value = CFNumberCreate(NULL, kCFNumberLongType, &number);
    aio_ax_put_value(element, attribute, value);
    CFRelease(value);
}

// The copy of `attribute` of `element` answers `error` from now on (0: its value again).
void l2_put_error(const char *element, const char *attribute, int error) {
    pthread_mutex_lock(&aio_lock);
    if (!l2_errors) l2_errors = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFStringRef e = aio_cf(element), a = aio_cf(attribute);
    CFStringRef key = aio_key(e, a);
    if (error) {
        CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &error);
        CFDictionarySetValue(l2_errors, key, v);
        CFRelease(v);
    } else {
        CFDictionaryRemoveValue(l2_errors, key);
    }
    CFRelease(key); CFRelease(e); CFRelease(a);
    pthread_mutex_unlock(&aio_lock);
}

AXError AXUIElementCopyAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef *value) {
    l2_wait_if_slow(element, attribute);
    int error = 0;
    pthread_mutex_lock(&aio_lock);
    aio_init();
    if (l2_errors && element && attribute && aio_trusted) {
        CFStringRef key = aio_key(element, attribute);
        CFNumberRef found = CFDictionaryGetValue(l2_errors, key);
        CFRelease(key);
        if (found) CFNumberGetValue(found, kCFNumberIntType, &error);
    }
    if (error) aio_record("copy", element, attribute, NULL);
    pthread_mutex_unlock(&aio_lock);
    if (!error) return aio_copy_value(element, attribute, value);
    if (value) *value = NULL;
    return (AXError)error;
}

// The string (or attributed string) for a range of an element's AXValue; recorded with the range asked ("location,length").
AXError AXUIElementCopyParameterizedAttributeValue(AXUIElementRef element, CFStringRef attribute, CFTypeRef parameter, CFTypeRef *result) {
    CFRange range = CFRangeMake(0, 0);
    int forRange = attribute && (CFEqual(attribute, CFSTR("AXStringForRange")) || CFEqual(attribute, CFSTR("AXAttributedStringForRange")))
        && parameter && CFGetTypeID(parameter) == AXValueGetTypeID() && AXValueGetType((AXValueRef)parameter) == kAXValueTypeCFRange
        && AXValueGetValue((AXValueRef)parameter, kAXValueTypeCFRange, &range);
    if (!forRange) return aio_copy_parameterized(element, attribute, parameter, result);
    if (result) *result = NULL;
    l2_wait_if_slow(element, attribute);
    pthread_mutex_lock(&aio_lock);
    aio_init();
    CFStringRef asked = CFStringCreateWithFormat(NULL, NULL, CFSTR("%ld,%ld"), (long)range.location, (long)range.length);
    aio_record("param", element, attribute, asked);
    CFRelease(asked);
    AXError answer = kAXErrorNoValue;
    if (!aio_trusted) {
        answer = kAXErrorAPIDisabled;
    } else if (!aio_asleep(element)) {
        CFStringRef key = aio_key(element, CFSTR("AXValue"));
        CFTypeRef whole = CFDictionaryGetValue(aio_values, key);
        CFRelease(key);
        if (whole && CFGetTypeID(whole) == CFStringGetTypeID()) {
            if (range.location < 0 || range.length < 0 || range.location + range.length > CFStringGetLength(whole)) {
                answer = kAXErrorIllegalArgument;
            } else {
                CFStringRef part = CFStringCreateWithSubstring(NULL, whole, range);
                if (CFEqual(attribute, CFSTR("AXStringForRange"))) {
                    if (result) *result = CFRetain(part);
                } else if (result) {
                    CFDictionaryRef none = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
                    *result = CFAttributedStringCreate(NULL, part, none);
                    CFRelease(none);
                }
                CFRelease(part);
                answer = kAXErrorSuccess;
            }
        }
    }
    pthread_mutex_unlock(&aio_lock);
    return answer;
}
"""#
}
