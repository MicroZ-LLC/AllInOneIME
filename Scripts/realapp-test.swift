import AppKit
import Carbon
#if canImport(FoundationModels)
import FoundationModels
#endif

let imeID = "com.allinoneime.inputmethod.AllInOneIME"

func currentInputSourceID() -> String? {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
          let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
    else { return nil }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
}

@discardableResult
func selectInputSource(_ id: String) -> Bool {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource],
          let source = list.first
    else { return false }
    return TISSelectInputSource(source) == noErr
}

func screenIsLocked() -> Bool {
    let value = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"]
    return (value as? Bool) == true || (value as? Int) == 1
}

let outputDirectory = URL(fileURLWithPath:
    CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") } ?? "/tmp/allinoneime-realtest")
let originalSourceFile = outputDirectory.appendingPathComponent("original-source.txt")
let configBackupFile = outputDirectory.appendingPathComponent("config.backup.json")

func imeIsRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: imeID).isEmpty
}

func imePanelFrames() -> [NSRect] {
    let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: imeID).map(\.processIdentifier))
    guard !pids.isEmpty,
          let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
    else { return [] }
    let screenHeight = NSScreen.screens.first?.frame.height ?? 0
    return windows.compactMap { window in
        guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
              let bounds = window[kCGWindowBounds as String],
              let rect = CGRect(dictionaryRepresentation: bounds as! CFDictionary)
        else { return nil }
        return NSRect(x: rect.minX, y: screenHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

final class RequestLog: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var lines: [String] = []
    private var partial = ""

    static func start(prefix: String = "conversion ") -> RequestLog? {
        let log = RequestLog()
        log.process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        log.process.arguments = ["stream", "--style", "compact", "--timeout", "3m", "--predicate",
                                 "subsystem == \"\(imeID)\" AND eventMessage BEGINSWITH \"\(prefix)\""]
        let pipe = Pipe()
        log.process.standardOutput = pipe
        log.process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak log] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            guard let log, let text = String(data: data, encoding: .utf8) else { return }
            log.lock.withLock {
                let parts = (log.partial + text).components(separatedBy: "\n")
                log.partial = parts.last ?? ""
                log.lines += parts.dropLast()
            }
        }
        do { try log.process.run() } catch { return nil }
        return log
    }

    var count: Int { lock.withLock { lines.count } }

    func done(after mark: Int) -> (id: Int, cached: Bool)? {
        let new = lock.withLock { Array(lines.dropFirst(mark)) }
        guard let id = new.lazy.compactMap({ Self.request($0, "started") }).first,
              let line = new.first(where: { Self.request($0, "done") == id }) else { return nil }
        return (id, line.contains("cache=true"))
    }

    func started(after mark: Int, saying text: String) -> Bool {
        lock.withLock { lines.dropFirst(mark).contains { $0.contains("] conversion ") && $0.contains(" started (") && $0.contains(text) } }
    }

    private static func request(_ line: String, _ word: String) -> Int? {
        guard let range = line.range(of: "] conversion ") else { return nil }
        let rest = line[range.upperBound...], digits = rest.prefix(while: \.isNumber)
        return rest.dropFirst(digits.count).hasPrefix(" \(word)") ? Int(digits) : nil
    }

    func lines(after mark: Int, containing text: String) -> [String] {
        lock.withLock { lines.dropFirst(mark).filter { $0.contains(text) } }
    }

    func stop() {
        if process.isRunning { process.terminate() }
    }
}

let keyCodes: [Character: UInt16] = [
    "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
    "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
    "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "9": 0x19,
    "7": 0x1A, "8": 0x1C, "0": 0x1D, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25,
    "j": 0x26, "k": 0x28, "n": 0x2D, "m": 0x2E, ",": 0x2B, ".": 0x2F, " ": 0x31,
]
let spaceCode: UInt16 = 0x31, returnCode: UInt16 = 0x24, escapeCode: UInt16 = 0x35, tabCode: UInt16 = 0x30
let deleteCode: UInt16 = 0x33, leftShiftCode: UInt16 = 0x38, leftOptionCode: UInt16 = 0x3A

final class Harness: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var textView: NSTextView!
    var failures = 0
    var passed = 0
    var skipped: [String: Int] = [:]
    var skipping: String?
    var inSection = false
    var checkedInSections = 0
    var originalSource: String?
    var dispatchThroughApp = true

    func check(_ ok: Bool, _ message: String) {
        if let skipping {
            print("– \(message) — skipped: \(skipping)")
            skipped[skipping, default: 0] += 1
        } else {
            print("\(ok ? "✓" : "✗") \(message)")
            if ok { passed += 1 } else { failures += 1 }
            if inSection { checkedInSections += 1 }
        }
        fflush(stdout)
    }

    static let secureInputSkip = "secure input (screen locked?)"
    let secureInputWait: TimeInterval = 30
    var secureInputWaitLeft: TimeInterval = 90
    var secureInputStayed = false

    func secureInputHeld() -> Bool { IsSecureEventInputEnabled() || screenIsLocked() }

    func secureInputGoes() -> Bool {
        guard secureInputHeld() else {
            secureInputStayed = false
            return true
        }
        guard !secureInputStayed, secureInputWaitLeft > 0 else { return false }
        let wait = min(secureInputWait, secureInputWaitLeft)
        let pid = (CGSessionCopyCurrentDictionary() as? [String: Any])?["kCGSSessionSecureInputPID"]
        note("secure input is on (pid \(pid ?? "?"))\(screenIsLocked() ? ", the screen is locked" : ""): waiting up to \(Int(wait)) s for it to go")
        let started = Date()
        while secureInputHeld(), Date().timeIntervalSince(started) < wait { pump(0.2) }
        secureInputWaitLeft -= Date().timeIntervalSince(started)
        secureInputStayed = secureInputHeld()
        return !secureInputStayed
    }

    func section(_ title: String) {
        print("— \(title)")
        fflush(stdout)
        inSection = true
        let wasSkipping = skipping != nil
        skipping = nil
        if !secureInputGoes() { skipping = Self.secureInputSkip }
        if let skipping { note("skipped: \(skipping)") }
        if wasSkipping, skipping == nil {
            reset()
            textView.string = ""
        }
    }

    func note(_ message: String) {
        print("  \(message)")
        fflush(stdout)
    }

    var marked: String {
        guard textView.hasMarkedText() else { return "" }
        return (textView.string as NSString).substring(with: textView.markedRange())
    }

    var committed: String {
        let text = textView.string as NSString
        guard textView.hasMarkedText() else { return text as String }
        return text.replacingCharacters(in: textView.markedRange(), with: "")
    }

    func pump(_ seconds: TimeInterval) {
        let until = Date().addingTimeInterval(seconds)
        repeat {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.01),
                                           inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
            }
        } while Date() < until
    }

    @discardableResult
    func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(skipping == nil ? timeout : min(timeout, 0.3))
        while !condition() {
            if Date() >= deadline { return false }
            pump(0.05)
        }
        return true
    }

    func dispatch(_ event: NSEvent) {
        if dispatchThroughApp {
            NSApp.sendEvent(event)
        } else {
            switch event.type {
            case .keyDown: textView.keyDown(with: event)
            case .keyUp: textView.keyUp(with: event)
            case .flagsChanged: textView.flagsChanged(with: event)
            default: break
            }
        }
    }

    let eventSource = CGEventSource(stateID: .hidSystemState)

    func cgFlags(_ flags: NSEvent.ModifierFlags) -> CGEventFlags {
        var out: CGEventFlags = []
        if flags.contains(.shift) { out.insert(.maskShift) }
        if flags.contains(.control) { out.insert(.maskControl) }
        if flags.contains(.option) { out.insert(.maskAlternate) }
        if flags.contains(.command) { out.insert(.maskCommand) }
        return out
    }

    func key(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        for down in [true, false] {
            guard let cg = CGEvent(keyboardEventSource: eventSource, virtualKey: code, keyDown: down) else { continue }
            var eventFlags = cg.flags
            eventFlags.subtract([.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskAlphaShift])
            cg.flags = eventFlags.union(cgFlags(flags))
            if let event = NSEvent(cgEvent: cg) { dispatch(event) }
        }
        pump(0.04)
    }

    func type(_ text: String) {
        for ch in text {
            guard let code = keyCodes[ch] else {
                print("✗ type(\"\(text)\"): no key for '\(ch)' in keyCodes")
                fflush(stdout)
                failures += 1
                continue
            }
            key(String(ch), code)
        }
    }

    func space(_ flags: NSEvent.ModifierFlags = []) { key(" ", spaceCode, flags) }
    func enter() { key("\r", returnCode) }
    func shiftEnter() { key("\r", returnCode, .shift) }
    func escape() { key("\u{1B}", escapeCode) }
    func backspace() { key("\u{7F}", deleteCode) }

    static func hasLatinLetter(_ s: String) -> Bool {
        s.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic }
    }

    var afterCommand: String {
        let text = marked
        guard let arrow = text.range(of: " › ") else { return text }
        return String(text[arrow.upperBound...])
    }

    static func wording(_ s: String) -> String { s.filter { !$0.isPunctuation && !$0.isWhitespace } }

    func confirmAll() {
        for _ in 0..<5 {
            space()
            _ = waitUntil(2) { !Self.hasLatinLetter(self.afterCommand) }
            if !Self.hasLatinLetter(afterCommand) { return }
        }
    }

    func command(_ prefix: String) {
        key("@", keyCodes["2"]!, .shift)
        type(prefix)
        key("\t", tabCode)
    }

    func tapShift() {
        for down in [true, false] {
            guard let cg = CGEvent(keyboardEventSource: eventSource, virtualKey: leftShiftCode, keyDown: down) else { return }
            cg.type = .flagsChanged
            cg.flags = down ? .maskShift : []
            if let event = NSEvent(cgEvent: cg) { dispatch(event) }
            pump(0.05)
        }
    }

    func tapOption() {
        for down in [true, false] {
            guard let cg = CGEvent(keyboardEventSource: eventSource, virtualKey: leftOptionCode, keyDown: down) else { return }
            cg.type = .flagsChanged
            cg.flags = down ? [.maskAlternate, CGEventFlags(rawValue: 0x20)] : []
            if let event = NSEvent(cgEvent: cg) { dispatch(event) }
            pump(0.05)
        }
    }

    func typesEnglish() -> Bool? {
        textView.string = ""
        type("a")
        _ = waitUntil(2) { !self.marked.isEmpty || !self.committed.isEmpty }
        let english: Bool? = !marked.isEmpty ? false : committed == "a" ? true : nil
        reset()
        textView.string = ""
        return english
    }

    func switchTo(english: Bool) -> Bool {
        for _ in 0..<3 {
            guard let now = typesEnglish() else { return false }
            if now == english { return true }
            tapShift()
            pump(0.3)
        }
        return typesEnglish() == english
    }

    func imePanelShown() -> Bool {
        let top = NSScreen.screens.first.map { $0.frame.maxY - 40 } ?? .greatestFiniteMagnitude
        return imePanelFrames().contains { $0.maxY < top }
    }

    lazy var actionKey = configValue("actionKey") as? String ?? "enter"

    func act() {
        switch actionKey {
        case "optionTap": tapOption()
        case "optionSpace": space(.option)
        case "space": space()
        default: enter()
        }
    }

    func asTyped() { key("\r", returnCode, .shift) }

    func reset() {
        if textView.hasMarkedText() {
            escape()
            escape()
            if textView.hasMarkedText() { textView.unmarkText() }
        }
        pump(0.1)
    }

    static func hasHan(_ s: String) -> Bool { s.unicodeScalars.contains { $0.properties.isIdeographic } }
    static func hasKana(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x31F0...0x31FF).contains($0.value) || (0xFF66...0xFF9D).contains($0.value) }
    }
    static func looksEnglish(_ s: String) -> Bool {
        !s.isEmpty && !hasHan(s) && s.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count >= 3
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 240, y: 420, width: 760, height: 240),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "AllInOneIME real-app test"
        let scroll = NSScrollView(frame: window.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        textView = NSTextView(frame: scroll.bounds)
        textView.autoresizingMask = [.width]
        textView.font = .systemFont(ofSize: 18)
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        scroll.documentView = textView
        window.contentView = scroll
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window.makeFirstResponder(textView)

        DispatchQueue.global().asyncAfter(deadline: .now() + 360) {
            print("✗ watchdog: test took too long")
            print("REALTEST FAILED (timeout)")
            fflush(stdout)
            exit(3)
        }
        DispatchQueue.main.async { self.run() }
    }

    func finish() -> Never {
        (skipping, inSection) = (nil, false)
        reset()
        finishing = true
        restoreConfig()
        restoreQuestions()
        if let extensionFolder { try? FileManager.default.removeItem(at: extensionFolder) }
        if let originalSource {
            selectInputSource(originalSource)
            pump(0.3)
            check(currentInputSourceID() == originalSource, "input source restored to \(originalSource)")
        }
        let png = window.contentView.flatMap { view -> Data? in
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep.representation(using: .png, properties: [:])
        }
        let out = outputDirectory
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        if let png, (try? png.write(to: out.appendingPathComponent("textview.png"))) != nil {
            note("text view snapshot: \(out.path)/textview.png")
        }
        print("--- document ---\n\(textView.string)\n----------------")
        let skippedCount = skipped.values.reduce(0, +)
        let counts = "\(passed) passed, \(failures) failed, \(skippedCount) skipped"
        let reasons = skipped.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
        if failures > 0 {
            print("REALTEST FAILED (\(failures)): \(counts)\(reasons.isEmpty ? "" : " (\(reasons))")")
        } else if skippedCount == 0 {
            print("REALTEST PASSED: \(counts)")
        } else if checkedInSections == 0 {
            print("Everything that types through the input method was skipped (\(reasons)): this run doesn't show it works.")
            print("REALTEST SKIPPED: \(counts) (\(reasons))")
        } else {
            print("REALTEST INCOMPLETE: \(counts) (\(reasons))")
        }
        fflush(stdout)
        exit(failures == 0 ? 0 : 1)
    }

    func run() {
        if !secureInputGoes(), screenIsLocked() {
            print("The screen is locked: nothing ran. Unlock the Mac, then run `make realtest` again.")
            print("REALTEST BLOCKED (screen locked): 0 passed, 0 failed, everything skipped")
            fflush(stdout)
            exit(4)
        }
        if !window.isKeyWindow {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            _ = waitUntil(3) { self.window.isKeyWindow }
        }
        note("app active: \(NSApp.isActive), window key: \(window.isKeyWindow), "
             + "text view first responder: \(window.firstResponder === textView)")
        if !window.isKeyWindow {
            dispatchThroughApp = false
            note("window is not key; delivering keys to the text view directly")
        }
        originalSource = currentInputSourceID()
        if let originalSource {
            try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
            try? originalSource.write(to: originalSourceFile, atomically: true, encoding: .utf8)
        }
        note("input source before: \(originalSource ?? "?")")
        let secure = (CGSessionCopyCurrentDictionary() as? [String: Any])?["kCGSSessionSecureInputPID"]
        note("secure input: \(IsSecureEventInputEnabled() ? "ON (pid \(secure ?? "?")) — translations will be refused" : "off")")

        check(setConfig {
            $0["provider"] = "bedrock"
            $0["inputLanguages"] = ["zh", "en"]
            $0["defaultInput"] = "zh"
            $0["typeOut"] = false
            $0["improveTranslates"] = false
            $0["outputLanguages"] = ["en", "zh"]
            $0["outputLanguage"] = "en"
            $0["extensionFolders"] = [String]()
            $0["findRaycastScripts"] = false
            $0["candidateLayout"] = "vertical"
        }, "config file readable, to set the test's languages")

        guard let context = textView.inputContext else {
            check(false, "text view has an input context")
            finish()
        }
        context.activate()
        context.selectedKeyboardInputSource = imeID
        pump(0.5)
        if context.selectedKeyboardInputSource != imeID { selectInputSource(imeID); pump(0.5) }
        check(context.selectedKeyboardInputSource == imeID,
              "AllInOneIME selected (context: \(context.selectedKeyboardInputSource ?? "nil"), system: \(currentInputSourceID() ?? "nil"))")
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)

        var reachable = false
        var shifts = 0
        let warmStart = Date()
        while Date().timeIntervalSince(warmStart) < 25 {
            let before = committed
            type("a")
            let answered = waitUntil(3) { !self.marked.isEmpty || self.committed != before }
            if answered, marked == "a" {
                reachable = true
                escape()
                break
            }
            if !marked.isEmpty { escape() } else if committed != before { backspace() }
            if answered, imeIsRunning(), shifts < 4 {
                tapShift()
                shifts += 1
            }
            pump(1)
        }
        if !reachable, secureInputHeld() { skipping = Self.secureInputSkip }
        check(reachable, String(format: "input method answers (%.1fs, process running: %@)",
                                Date().timeIntervalSince(warmStart), imeIsRunning() ? "yes" : "no"))
        guard reachable else { finish() }
        textView.string = ""

        section("level one: pinyin")
        type("nihao")
        check(waitUntil(3) { self.marked.replacingOccurrences(of: " ", with: "") == "nihao" },
              "pinyin is marked inline (\(marked))")
        _ = waitUntil(2) { !imePanelFrames().isEmpty }
        let panels = imePanelFrames()
        if let caret = Optional(textView.firstRect(forCharacterRange: textView.markedRange(), actualRange: nil)),
           let panel = panels.first {
            let below = panel.maxY <= caret.minY + 1 && caret.minY - panel.maxY < 40
            let aligned = abs(panel.minX - caret.minX) < 120
            check(below && aligned, "candidate panel sits under the caret (panel \(panel.integral), caret \(caret.integral))")
        } else {
            note("candidate panel not on screen (\(panels.count) windows; expected while the screen is locked)")
        }
        space()
        check(waitUntil(3) { self.committed == "你好" && self.marked.isEmpty }, "Space inserts 你好 (document: '\(committed)')")

        section("pass-through")
        key(",", keyCodes[","]!)
        check(waitUntil(2) { self.committed == "你好，" }, "',' types a Chinese comma")
        enter()
        check(waitUntil(2) { self.committed == "你好，\n" }, "Enter with nothing pending makes a new line")
        type("ceshi")
        _ = waitUntil(2) { !self.marked.isEmpty }
        escape()
        check(waitUntil(2) { self.marked.isEmpty && self.committed == "你好，\n" }, "Esc cancels pinyin")
        reset()

        section("level two: @improve polishes (live Bedrock, key: \(actionKey))")
        textView.string = ""
        command("i")
        check(waitUntil(2) { self.marked == "improve › " }, "@i Tab picks @improve (marked: '\(marked)')")
        type("wojintianyoudianbushufu")
        _ = waitUntil(3) { self.marked != "improve › " }
        confirmAll()
        check(waitUntil(3) { Self.hasHan(self.afterCommand) && !Self.hasLatinLetter(self.afterCommand) },
              "sentence confirmed (marked: \(marked))")
        let sentence = afterCommand.trimmingCharacters(in: .whitespaces)
        let started = Date()
        act()
        let polishedChinese = waitUntil(20) {
            if self.committed.isEmpty { self.space() }
            return !self.committed.isEmpty
        }
        let version = committed
        check(polishedChinese && Self.hasHan(version) && !Self.hasLatinLetter(version) && marked.isEmpty
              && Self.wording(version) != Self.wording(sentence),
              String(format: "Space inserts a Chinese version, worded anew, after %.1fs: '%@' (from '%@')",
                     Date().timeIntervalSince(started), version, sentence))
        reset()

        section("level two: @translate, digit 2")
        textView.string = ""
        command("tr")
        check(waitUntil(2) { self.marked == "translate › " }, "@tr Tab picks @translate (marked: '\(marked)')")
        type("zhegexiangmudejindutaimanle")
        _ = waitUntil(3) { self.marked != "translate › " }
        if actionKey == "space" { confirmAll() }
        act()
        check(waitUntil(3) { Self.hasHan(self.afterCommand) && !Self.hasLatinLetter(self.afterCommand) },
              "sentence converted and sent (\(marked))")
        let picked = waitUntil(20) {
            if self.committed.isEmpty { self.key("2", keyCodes["2"]!); self.pump(0.3) }
            return !self.committed.isEmpty
        }
        check(picked && Self.looksEnglish(committed) && marked.isEmpty, "digit 2 inserts an English version: '\(committed)'")
        reset()

        section("level two: 0 / Esc")
        textView.string = ""
        command("i")
        type("nihao")
        space()
        act()
        key("0", keyCodes["0"]!)
        check(waitUntil(3) { self.committed == "你好" && self.marked.isEmpty }, "0 inserts the Chinese original")
        command("i")
        type("nihao")
        space()
        act()
        escape()
        check(waitUntil(3) { self.marked == "improve › 你好" && self.committed == "你好" }, "Esc returns to the draft")
        type("ma")
        space()
        check(waitUntil(3) { self.afterCommand.hasPrefix("你好") && self.afterCommand.count == 3
                             && Self.hasHan(String(self.afterCommand.suffix(1))) },
              "typing continues the sentence (\(marked))")
        let continued = "@improve " + afterCommand
        asTyped()
        check(waitUntil(3) { self.committed == "你好" + continued && self.marked.isEmpty },
              "⇧Return inserts it as typed (document: '\(committed)')")
        reset()

        section("⇧Space")
        textView.string = ""
        type("nihao")
        space(.shift)
        check(waitUntil(3) { self.committed == "你好" && self.marked.isEmpty }, "⇧Space picks 你好, like Space")
        space(.shift)
        check(waitUntil(2) { self.committed == "你好 " && self.marked.isEmpty },
              "with nothing pending, ⇧Space types a space ('\(committed)')")
        reset()

        section("Shift: English / Chinese")
        textView.string = ""
        tapShift()
        type("abc")
        check(waitUntil(2) { self.committed == "abc" && self.marked.isEmpty }, "after Shift, letters are typed as English ('\(committed)')")
        key("", keyCodes["e"]!, .option)
        type("e")
        check(waitUntil(2) { self.committed == "abcé" && self.marked.isEmpty }, "⌥E E types é ('\(committed)')")
        command("i")
        type("caf")
        key("", keyCodes["e"]!, .option)
        type("e")
        check(waitUntil(2) { self.marked.hasSuffix(" café") }, "⌥E E types é in a command's text (\(marked))")
        reset()
        section("English @improve (live Bedrock)")
        textView.string = ""
        command("i")
        let words = ["this", "is", "a", "blocker", "bug", "your", "team", "need", "fix", "it", "asap"]
        for word in words {
            type(word)
            space()
        }
        check(waitUntil(2) { self.marked == "improve › " + words.joined(separator: " ") + " " }, "sentence drafted (\(marked))")
        let polishStarted = Date()
        act()
        let polished = waitUntil(20) {
            if self.committed.isEmpty { self.space() }
            return !self.committed.isEmpty
        }
        check(polished && Self.looksEnglish(committed) && committed != words.joined(separator: " ") && marked.isEmpty,
              String(format: "the action key polishes, Space inserts after %.1fs: '%@'", Date().timeIntervalSince(polishStarted), committed))
        textView.string = ""
        tapShift()
        type("ni")
        check(waitUntil(2) { !self.marked.isEmpty }, "after Shift again, pinyin input is back (marked: \(marked))")
        reset()

        appleModel()
        selectionCommands()
        refineResults()
        horizontalAndReport()
        atAfterAWord()
        recentQuestions()
        questionConversation()
        extensions()
        perAppSettings()
        redaction()
        frenchAndKorean()
        finish()
    }

    func selectionCommands() {
        section("commands on the selected text (live Bedrock)")
        let text = "Dear team, this sentance have a error. Thanks!"
        let part = "this sentance have a error."
        let range = (text as NSString).range(of: part)
        func panelShown() -> Bool {
            let top = NSScreen.screens.first.map { $0.frame.maxY - 40 } ?? .greatestFiniteMagnitude
            return imePanelFrames().contains { $0.maxY < top }
        }
        func select() {
            reset()
            if panelShown() { escape(); escape() }
            textView.string = text
            textView.setSelectedRange(range)
            pump(0.2)
        }
        func untouched() -> Bool { textView.string == text && textView.selectedRange() == range && !textView.hasMarkedText() }
        select()
        command("i")
        pump(0.4)
        check(untouched() && panelShown(),
              "@improve on part of the text: the text view unchanged, the part still selected, the command in the panel")
        escape()
        check(waitUntil(2) { untouched() }, "Esc: the text and its selection as they were ('\(textView.string)', \(textView.selectedRange()))")

        select()
        command("i")
        type("nihao")
        pump(0.3)
        check(untouched() && panelShown(), "pinyin in the command's text: in the panel, the text view still untouched")
        space()
        escape()
        check(waitUntil(2) { untouched() }, "Space picks 你好 into the command, Esc gives it up: as it was")

        select()
        command("i")
        asTyped()
        check(waitUntil(2) { untouched() }, "⇧Return inserts nothing: no @improve over the selection ('\(textView.string)')")

        select()
        command("i")
        act()
        pump(0.5)
        escape()
        check(waitUntil(2) { untouched() && panelShown() }, "Esc in level two goes back to the command, the text untouched")
        escape()
        check(waitUntil(2) { untouched() }, "Esc again: the text and its selection as they were")

        select()
        command("i")
        let started = Date()
        act()
        let picked = waitUntil(25) {
            if self.textView.string == text { self.space() }
            return self.textView.string != text
        }
        let result = textView.string
        let middle = result.hasPrefix("Dear team, ") && result.hasSuffix(" Thanks!") ? String(result.dropFirst(11).dropLast(8)) : ""
        check(picked && !middle.isEmpty && middle != part && Self.looksEnglish(middle) && !result.contains("improve")
              && !textView.hasMarkedText(),
              String(format: "the first version replaces exactly the selection, after %.1fs: '%@'", Date().timeIntervalSince(started), result))

        select()
        command("i")
        textView.setSelectedRange(NSRange(location: 0, length: 4))
        pump(0.2)
        type("a")
        check(waitUntil(2) { self.marked == "a" && self.committed == String(text.dropFirst(4)) },
              "a selection moved meanwhile gives the command up; the next key types as usual ('\(committed)' + '\(marked)')")
        reset()
        textView.string = ""
    }

    func refineResults() {
        section("refine the results: shorter (live Bedrock)")
        reset()
        textView.string = ""
        tapShift()
        let words = ["i", "wanted", "to", "let", "you", "know", "that", "the", "meeting", "we", "planned", "for", "tomorrow",
                     "morning", "has", "been", "moved", "to", "the", "afternoon", "because", "the", "big", "room", "was", "not",
                     "free", "and", "several", "people", "could", "not", "join", "that", "early"]
        let sentence = words.joined(separator: " ")
        func draft() -> Bool {
            command("i")
            for word in words {
                type(word)
                space()
            }
            return waitUntil(2) { self.marked == "improve › " + sentence + " " }
        }
        func settled(_ timeout: TimeInterval, quiet: TimeInterval = 1) -> Bool {
            var last = imePanelFrames(), since = Date()
            return waitUntil(timeout) {
                let now = imePanelFrames()
                if now != last { last = now; since = Date() }
                return !now.isEmpty && Date().timeIntervalSince(since) >= quiet
            }
        }
        let requests = RequestLog.start()
        _ = waitUntil(5) { (requests?.count ?? 1) > 0 }
        func actUntilAllIn(_ timeout: TimeInterval) -> Bool? {
            let mark = requests?.count ?? 0
            act()
            guard let requests else { return settled(timeout, quiet: 3) ? false : nil }
            var done: (id: Int, cached: Bool)?
            _ = waitUntil(timeout) { done = requests.done(after: mark); return done != nil }
            pump(0.3)
            return done?.cached
        }
        func endSection() {
            requests?.stop()
            reset()
            textView.string = ""
            tapShift()
        }
        check(draft(), "sentence drafted in English (\(marked))")
        let firstIn = actUntilAllIn(40)
        let improved = firstIn != nil && waitUntil(5) {
            if self.committed.isEmpty { self.space() }
            return !self.committed.isEmpty
        }
        let first = committed, kept = firstIn == true ? " (from the cache)" : ""
        check(improved && Self.looksEnglish(first) && marked.isEmpty,
              "@improve inserts its first version, once all its results are in\(kept): '\(first)'")
        guard improved, marked.isEmpty else { return endSection() }
        textView.string = ""
        check(draft(), "the same sentence again")
        let started = Date()
        let againIn = actUntilAllIn(10)
        check(requests == nil ? againIn != nil : againIn == true,
              String(format: "its results are all in at once, from the cache (%.1fs%@)", Date().timeIntervalSince(started),
                     requests == nil ? "; no log of the input method's: only the panel settled" : ""))
        requests?.stop()
        type("shorter")
        pump(0.3)
        check(marked == "improve › " + sentence + " ", "'shorter' goes to the refine line: the sentence is as it was (\(marked))")
        shiftEnter()
        let refining = Date()
        let picked = waitUntil(25) {
            if self.committed.isEmpty { self.key("1", keyCodes["1"]!); self.pump(0.3) }
            return !self.committed.isEmpty
        }
        let refined = committed
        check(picked && Self.looksEnglish(refined) && marked.isEmpty && refined != first && refined.count < first.count,
              String(format: "⇧⏎ refines and 1 inserts the refined version after %.1fs: '%@' (%d characters, was %d)",
                     Date().timeIntervalSince(refining), refined, refined.count, first.count))
        endSection()
    }

    func appleModel() {
        var available = false
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { available = SystemLanguageModel.default.isAvailable }
        #endif
        section("Apple Intelligence on this Mac (on-device model)")
        guard available else {
            note("skipped: Apple Intelligence isn't available on this Mac")
            return
        }
        let provider = configValue("provider")
        guard setConfig({ $0["provider"] = "apple" }) else {
            check(false, "config file readable, to choose Apple Intelligence")
            return
        }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)

        textView.string = ""
        tapShift()
        command("i")
        let words = ["i", "think", "we", "should", "moved", "the", "meeting", "to", "next", "week"]
        for word in words {
            type(word)
            space()
        }
        check(waitUntil(2) { self.marked == "improve › " + words.joined(separator: " ") + " " }, "sentence drafted (\(marked))")
        var started = Date()
        act()
        let polished = waitUntil(20) {
            if self.committed.isEmpty { self.space() }
            return !self.committed.isEmpty
        }
        check(polished && Self.looksEnglish(committed) && committed != words.joined(separator: " ") && marked.isEmpty,
              String(format: "on-device @improve: Space inserts a polished English version after %.1fs: '%@'",
                     Date().timeIntervalSince(started), committed))
        reset()
        textView.string = ""
        tapShift()

        command("i")
        type("mingtiankaihuiwokenengyaochidao")
        _ = waitUntil(3) { self.marked != "improve › " }
        confirmAll()
        check(waitUntil(3) { Self.hasHan(self.afterCommand) && !Self.hasLatinLetter(self.afterCommand) },
              "sentence confirmed (marked: \(marked))")
        started = Date()
        act()
        let chinese = waitUntil(20) {
            if self.committed.isEmpty { self.space() }
            return !self.committed.isEmpty
        }
        check(chinese && Self.hasHan(committed) && marked.isEmpty,
              String(format: "on-device @improve on pinyin: a Chinese version after %.1fs: '%@'",
                     Date().timeIntervalSince(started), committed))
        reset()
        textView.string = ""
        _ = setConfig { $0["provider"] = provider }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
    }

    func horizontalAndReport() {
        section("candidates in a row, @reportissue's preview")
        _ = setConfig { $0["candidateLayout"] = "vertical" }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        textView.string = ""
        type("rq")
        _ = waitUntil(2) { !imePanelFrames().isEmpty }
        let column = imePanelFrames().first
        reset()
        textView.string = ""
        guard setConfig({ $0["candidateLayout"] = "horizontal" }) else {
            check(false, "config file readable, to lay the candidates out in a row")
            return
        }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        textView.string = ""
        type("rq")
        _ = waitUntil(2) { !imePanelFrames().isEmpty }
        if let panel = imePanelFrames().first {
            check(panel.width > panel.height && panel.height < 120 && column.map { panel.height < $0.height } != false,
                  "the candidates are in a row (panel \(panel.integral); in a column \(column.map { "\($0.integral)" } ?? "-"))")
        } else {
            note("candidate panel not on screen (expected while the screen is locked)")
        }
        key("", 0x7C)
        space()
        check(waitUntil(2) { self.committed.contains("/") && self.marked.isEmpty },
              "→ then Space inserts the second candidate, today's date with slashes ('\(committed)')")
        reset()
        textView.string = ""

        command("reporti")
        check(waitUntil(2) { self.marked == "reportissue › " }, "@reporti Tab picks @reportissue (\(marked))")
        let before = imePanelFrames().first?.height ?? 0
        act()
        pump(0.6)
        let after = imePanelFrames().first?.height ?? 0
        check(marked == "reportissue › " && committed.isEmpty && (before == 0 || after > before),
              "the action key shows what the issue holds, nothing opened or typed (panel \(Int(before)) → \(Int(after)) high)")
        escape()
        check(waitUntil(2) { self.marked == "reportissue › " }, "Esc goes back to the title (\(marked))")
        escape()
        check(waitUntil(2) { self.marked.isEmpty && self.committed.isEmpty }, "Esc again clears it ('\(committed)')")
        reset()
        textView.string = ""
        _ = setConfig { $0["candidateLayout"] = "vertical" }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
    }

    func atAfterAWord() {
        section("@ after a word, → on a lone @")
        textView.string = ""
        guard switchTo(english: true) else {
            check(false, "the field types English letters, for the address")
            return
        }
        let at = { self.key("@", keyCodes["2"]!, .shift) }
        check(waitUntil(5) { !self.imePanelShown() }, "no input method panel up before the address")
        var listShown = false, markedSeen = ""
        func watch(_ seconds: TimeInterval) {
            let until = Date().addingTimeInterval(seconds)
            repeat {
                listShown = listShown || imePanelShown()
                if markedSeen.isEmpty { markedSeen = marked }
                pump(0.02)
            } while Date() < until
        }
        type("bob")
        at()
        watch(0.4)
        let afterAt = committed
        for ch in "example.com" {
            type(String(ch))
            watch(0.05)
        }
        check(waitUntil(2) { self.committed == "bob@example.com" } && marked.isEmpty && !listShown && markedSeen.isEmpty,
              "an email address goes in as typed, the list never shown ('\(committed)', '\(afterAt)' after the @; "
                + "marked '\(marked)'\(markedSeen.isEmpty ? "" : ", '\(markedSeen)' on the way")\(listShown ? ", a panel shown" : ""))")
        space()
        at()
        check(waitUntil(2) { self.committed.hasSuffix(" @") } && marked.isEmpty, "after a space, @ is text (committed '\(committed)')")
        reset()
        textView.string = ""
        type("ab")
        key("", 0x7B)
        key("", 0x7B)
        at()
        check(waitUntil(2) { self.marked == "@" }, "at the start of the text @ opens the list (marked '\(marked)')")
        key("", 0x7C)
        check(waitUntil(2) { self.committed == "@ab" && self.marked.isEmpty } && waitUntil(2) { !self.imePanelShown() },
              "→ leaves the @ as typed and the list closes ('\(committed)')")
        type("x")
        check(waitUntil(2) { self.committed == "@axb" }, "…and the caret moved on: x lands after the a ('\(committed)')")
        reset()
        textView.string = ""
        _ = switchTo(english: false)
    }

    func redaction() {
        section("hiding sensitive information from the AI (live)")
        let before = configValue("redaction")
        guard setConfig({ $0["redaction"] = ["enabled": true] }) else {
            check(false, "config file readable, to turn on hiding sensitive information")
            return
        }
        defer { _ = setConfig { $0["redaction"] = before } }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        let email = "rt.tester@example.com", phone = "555-123-4567"
        let text = "pls tell \(email) the meeting moved, or call \(phone) tomorow"
        reset()
        textView.string = text
        textView.setSelectedRange(NSRange(location: 0, length: (text as NSString).length))
        pump(0.2)
        command("i")
        let started = Date()
        act()
        let picked = waitUntil(25) {
            if self.textView.string == text { self.space() }
            return self.textView.string != text
        }
        let result = textView.string
        check(picked && result.contains(email) && result.contains(phone) && !result.contains("[EMAIL") && !result.contains("[PHONE")
              && !result.contains("improve") && !textView.hasMarkedText(),
              String(format: "the version picked has the real email and number back, after %.1fs: '%@'", Date().timeIntervalSince(started), result))
        reset()
        textView.string = ""
    }

    var extensionFolder: URL?

    static let typoSentence = "Thanks for the quick reply, I will look into the report tomorrow morning and write back "
        + "before lunch. The team has been busy with the release this week, but this one matters, so we will make "
        + "time for it and keep you posted on what we find."

    var typoSeen = false

    func extensions() {
        section("script extensions (a temporary folder)")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-realtest-\(UUID().uuidString)")
        extensionFolder = folder
        let scripts = [
            "rtlist.sh": "# @allinoneime.output list\n# @allinoneime.input optional\n"
                + #"printf '{"items": [{"title": "Row one", "arg": "rt-row-one"}, {"title": "Row two", "arg": "rt-row-two"}]}\n'"#,
            "rtecho.sh": "# @allinoneime.input none\necho rt-insert-ok",
            "rttypo.sh": "# @allinoneime.input none\necho '\(Self.typoSentence)'",
        ]
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, body) in scripts {
                let file = folder.appendingPathComponent(name)
                try Data(("#!/bin/bash\n# @allinoneime.schemaVersion 1\n" + body + "\n").utf8).write(to: file)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            }
        } catch {
            check(false, "the test's extensions written (\(error))")
            return
        }
        guard setConfig({ $0["extensionFolders"] = [folder.path] }) else {
            check(false, "config file readable, to add the test's extension folder")
            return
        }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(1.5)
        textView.string = ""

        command("rtlist")
        check(waitUntil(2) { self.marked == "rtlist › " }, "@rtlist is picked from the list (\(marked))")
        pump(1)
        key("", 0x7D)
        act()
        check(waitUntil(3) { self.committed == "rt-row-two" && self.marked.isEmpty },
              "the list's rows are shown, and the action key inserts the one picked ('\(committed)')")
        reset()
        textView.string = ""

        command("rtecho")
        pump(0.5)
        check(marked == "rtecho › " && committed.isEmpty, "Tab completes a command that takes no input, without running it (\(marked))")
        act()
        let inserted = waitUntil(5) {
            if self.committed.isEmpty, !self.marked.isEmpty { self.space() }
            return self.committed == "rt-insert-ok"
        }
        check(inserted && marked.isEmpty, "the action key runs it, and what it printed is inserted ('\(committed)')")
        reset()
        textView.string = ""
        typedOutWithTypos()
    }

    func typedOutWithTypos() {
        guard setConfig({ $0["typeOut"] = true; $0["typeOutRate"] = 40; $0["typeOutMistakes"] = true }) else {
            check(false, "config file readable, to type results out with typos")
            return
        }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        textView.string = ""
        typoSeen = false
        let ime = UserDefaults(suiteName: imeID)
        let noTypos = "typeOutNoTyposApps"
        let me = Bundle.main.bundleIdentifier ?? "com.allinoneime.realtest"
        ime?.set((ime?.stringArray(forKey: noTypos) ?? []).filter { $0 != me }, forKey: noTypos)
        let observer = NotificationCenter.default.addObserver(forName: NSText.didChangeNotification, object: textView,
                                                              queue: nil) { [weak self] _ in
            guard let self, !Self.typoSentence.hasPrefix(self.committed) else { return }
            self.typoSeen = true
        }
        var typed = true
        var runs = 0
        while runs < 3, !typoSeen {
            runs += 1
            textView.string = ""
            command("rttypo")
            pump(0.5)
            act()
            typed = waitUntil(40) {
                if self.committed.isEmpty, !self.marked.isEmpty { self.space() }
                return self.committed == Self.typoSentence
            } && marked.isEmpty && typed
            pump(0.3)
            reset()
        }
        NotificationCenter.default.removeObserver(observer)
        check(typed && committed == Self.typoSentence && marked.isEmpty,
              "typed out with typos on, the text is exactly what it printed ('\(committed)')")
        check(typoSeen, "…with typos in the text view on the way, each taken back (\(runs) run\(runs == 1 ? "" : "s"))")
        ime?.synchronize()
        check(!(UserDefaults(suiteName: imeID)?.stringArray(forKey: noTypos) ?? []).contains(me),
              "…and the NSTextView isn't remembered as a field that can't take typos back")
        reset()
        textView.string = ""
        _ = setConfig { $0["typeOut"] = false; $0["typeOutMistakes"] = false }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
    }

    func perAppSettings() {
        section("per-app settings (this app: English, no AI)")
        let me = Bundle.main.bundleIdentifier ?? "com.allinoneime.realtest"
        guard setConfig({ $0["appProfiles"] = [me: ["inputLanguage": "en", "noAI": true]] }) else {
            check(false, "config file readable, to give this app its own settings")
            return
        }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        textView.string = ""
        type("hi")
        check(waitUntil(2) { self.committed == "hi" && self.marked.isEmpty }, "this app's field starts in English ('\(committed)')")
        textView.string = ""
        command("i")
        type("hello")
        check(waitUntil(2) { self.afterCommand == "hello" }, "@improve with its text (\(marked))")
        act()
        pump(2)
        check(marked == "improve › hello" && committed.isEmpty,
              "the action key sends nothing to the AI here: the draft stays, nothing inserted (\(marked))")
        reset()
        textView.string = ""
        guard setConfig({ $0["appProfiles"] = [String: Any]() }) else { return }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        type("a")
        check(waitUntil(2) { self.marked == "a" }, "without them, the field starts in pinyin again (marked: \(marked))")
        reset()
        textView.string = ""
    }

    func frenchAndKorean() {
        section("French (AZERTY), Korean, Hindi")
        let before = configValues(["inputLanguages", "defaultInput", "keyboardLayouts"])
        guard addTestLanguages() else {
            check(false, "config file readable, to add French and Korean for the test")
            return
        }
        defer { putBack(before) }
        window.makeFirstResponder(nil)
        pump(0.5)
        window.makeFirstResponder(textView)
        pump(0.8)
        textView.string = ""
        type("q")
        check(waitUntil(2) { self.committed == "a" }, "in French the A key of AZERTY types 'a' ('\(committed)')")
        key("", 0x21)
        type("e")
        check(waitUntil(2) { self.committed == "aê" && self.marked.isEmpty }, "^ then e types ê ('\(committed)')")
        tapShift()
        textView.string = ""
        type("gksrmf")
        check(waitUntil(2) { self.committed == "한" && self.marked == "글" }, "after Shift, Korean: g k s r m f → 한 and 글 being typed ('\(committed)' + '\(marked)')")
        space()
        check(waitUntil(2) { self.committed == "한글 " && self.marked.isEmpty }, "Space finishes 글 and types a space ('\(committed)')")
        command("tr")
        type("dkssud")
        check(waitUntil(2) { self.marked.hasSuffix(" 안녕") }, "Hangul in a command's text (\(marked))")
        reset()
        for (digit, english) in [("1", true), ("2", false)] {
            textView.string = ""
            command("tr")
            for (index, word) in ["dhsmf", "ahadl", "wha", "dks", "whgdkdy"].enumerated() {
                if index > 0 { space() }
                type(word)
            }
            check(waitUntil(2) { self.afterCommand == "오늘 몸이 좀 안 좋아요" }, "Korean sentence after @translate (\(marked))")
            if actionKey == "space" { space() }
            act()
            let inserted = waitUntil(20) {
                if self.committed.isEmpty { self.key(digit, keyCodes[Character(digit)]!); self.pump(0.3) }
                return !self.committed.isEmpty
            }
            let line = committed
            check(inserted && marked.isEmpty
                  && (english ? Self.looksEnglish(line) : Self.hasHan(line) && !Self.hasKana(line) && !Self.hasLatinLetter(line) && !line.contains("요")),
                  "@translate from Korean: \(digit) inserts the \(english ? "English" : "Chinese") line: '\(line)'")
            reset()
        }
        tapShift()
        textView.string = ""
        type("namaste")
        check(waitUntil(2) { self.marked == "नमस्ते" }, "Shift again: Hindi, namaste shows नमस्ते (marked: \(marked))")
        space()
        check(waitUntil(2) { self.committed == "नमस्ते " && self.marked.isEmpty }, "Space inserts नमस्ते and a space ('\(committed)')")
        type("hai")
        key(".", keyCodes["."]!)
        check(waitUntil(2) { self.committed == "नमस्ते है।" }, "hai then . types है। ('\(committed)')")
        reset()
        tapShift()
        textView.string = ""
        type("ni")
        check(waitUntil(2) { !self.marked.isEmpty }, "Shift again: pinyin (marked: \(marked))")
        reset()
        tapShift()
        textView.string = ""
        type("q")
        check(waitUntil(2) { self.committed == "q" }, "Shift again: English, the system's layout ('\(committed)')")
    }

    func recentQuestions() {
        section("@question: recent questions (live Bedrock)")
        _ = setConfig { $0["rememberQuestions"] = true }
        savedQuestions = (try? Data(contentsOf: Self.questionsURL)) ?? Data()
        try? FileManager.default.removeItem(at: Self.questionsURL)
        defer { restoreQuestions() }
        func kept() -> String { (try? Data(contentsOf: Self.questionsURL)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
        func insertAnswer(_ timeout: TimeInterval) -> Bool {
            waitUntil(timeout) {
                if self.committed.isEmpty { self.space() }
                return !self.committed.isEmpty
            }
        }
        reset()
        textView.string = ""
        command("q")
        type("yijiayidengyuji")
        act()
        let asked = insertAnswer(25)
        let answer = committed
        check(asked && Self.hasHan(answer) && marked.isEmpty, "@question answers, Space inserts it: '\(answer.prefix(40))'")
        check(waitUntil(2) { kept().contains("一加一等于几") }, "the question and its answer are kept in recent-questions.json")

        textView.string = ""
        command("q")
        pump(0.3)
        key("1", keyCodes["1"]!)
        let started = Date()
        let shown = insertAnswer(3)
        check(shown && committed == answer && marked.isEmpty,
              String(format: "1 shows the saved answer at once (%.1fs), Space inserts the same text ('%@')",
                     Date().timeIntervalSince(started), String(committed.prefix(40))))

        textView.string = ""
        command("q")
        pump(0.3)
        key("1", keyCodes["1"]!)
        pump(0.3)
        let before = kept()
        key("r", keyCodes["r"]!, .command)
        let again = insertAnswer(25)
        check(again && Self.hasHan(committed) && marked.isEmpty, "⌘R asks again, Space inserts the fresh answer: '\(committed.prefix(40))'")
        check(waitUntil(2) { kept() != before } && kept().components(separatedBy: "\"question\"").count == 2,
              "the fresh answer takes the old one's place (one question kept)")
        reset()
        textView.string = ""
    }

    func questionConversation() {
        section("@question: a conversation (live Bedrock)")
        let before = configValues(["questionContinueIn", "rememberQuestions"])
        _ = setConfig {
            $0["questionContinueIn"] = ["copy", "chatgpt"]
            $0["rememberQuestions"] = false
        }
        let pasteboard = NSPasteboard.general
        let clipboard = pasteboard.string(forType: .string)
        defer {
            pasteboard.clearContents()
            if let clipboard { pasteboard.setString(clipboard, forType: .string) }
            reset()
            textView.string = ""
            tapShift()
            putBack(before)
        }
        reset()
        textView.string = ""
        pump(1)
        tapShift()
        let requests = RequestLog.start()
        _ = waitUntil(5) { (requests?.count ?? 1) > 0 }
        defer { requests?.stop() }
        func answered(after mark: Int, _ timeout: TimeInterval) -> Bool {
            guard let requests else {
                var last = imePanelFrames(), since = Date()
                return waitUntil(timeout) {
                    let now = imePanelFrames()
                    if now != last { last = now; since = Date() }
                    return !now.isEmpty && Date().timeIntervalSince(since) >= 3
                }
            }
            let done = waitUntil(timeout) { requests.done(after: mark) != nil }
            pump(0.5)
            return done
        }
        func height() -> CGFloat { imePanelFrames().map(\.height).max() ?? 0 }
        command("q")
        for (index, word) in ["what", "is", "the", "capital", "of", "france"].enumerated() {
            if index > 0 { space() }
            type(word)
        }
        let first = requests?.count ?? 0
        act()
        check(answered(after: first, 25) && marked.hasPrefix("question › what is the capital of france") && committed.isEmpty,
              "round 1 answered, the panel up (\(marked))")
        let one = height()
        for (index, word) in ["and", "its", "population"].enumerated() {
            if index > 0 { space() }
            type(word)
        }
        pump(0.3)
        check(committed.isEmpty && marked.hasPrefix("question › what is the capital of france"),
              "the follow-up goes to the next question's line, not the text (\(marked))")
        let second = requests?.count ?? 0
        shiftEnter()
        let roundTwo = answered(after: second, 25)
        check(roundTwo && (requests?.started(after: second, saying: "@question round 2") ?? true) && committed.isEmpty,
              "⇧⏎ asks it as round 2 of the conversation")
        let two = height()
        check(two > 0, "the panel shows round 2, sized to it (\(Int(one)) → \(Int(two)) points)")
        key("\r", returnCode, .command)
        pump(0.3)
        pasteboard.clearContents()
        key("1", keyCodes["1"]!, .command)
        let copied = waitUntil(3) { pasteboard.string(forType: .string)?.contains("**A:**") == true }
        let text = pasteboard.string(forType: .string) ?? ""
        check(copied && text.hasPrefix("**Q:** what is the capital of france") && text.contains("**Q:** and its population")
              && text.components(separatedBy: "**A:** ").count == 3 && committed.isEmpty && marked.isEmpty,
              "after ⌘⏎ the hand-off row is up and ⌘1 (copy) puts both rounds on the clipboard, nothing inserted")
    }

    var savedQuestions: Data?
    static let questionsURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/AllInOneIME/recent-questions.json")

    func restoreQuestions() {
        guard let saved = savedQuestions else { return }
        if saved.isEmpty {
            try? FileManager.default.removeItem(at: Self.questionsURL)
        } else if (try? saved.write(to: Self.questionsURL, options: .atomic)) != nil {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.questionsURL.path)
        }
        savedQuestions = nil
    }

    var savedConfig: Data?
    static let configURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/allinoneime/config.json")

    func setConfig(_ change: (inout [String: Any]) -> Void) -> Bool {
        guard let data = try? Data(contentsOf: Self.configURL),
              var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        if savedConfig == nil {
            savedConfig = data
            try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
            try? data.write(to: configBackupFile)
        }
        change(&json)
        guard let out = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) else { return false }
        return (try? out.write(to: Self.configURL, options: .atomic)) != nil
    }

    func addTestLanguages() -> Bool {
        setConfig {
            $0["inputLanguages"] = ["fr", "ko", "hi", "zh", "en"]
            $0["defaultInput"] = "fr"
            $0["keyboardLayouts"] = [String: String]()
        }
    }

    func configValues(_ keys: [String]) -> [(key: String, value: Any?)] { keys.map { ($0, configValue($0)) } }

    func putBack(_ values: [(key: String, value: Any?)]) {
        _ = setConfig { json in for (key, value) in values { json[key] = value } }
    }

    var finishing = false

    func restoreConfig() {
        guard finishing else {
            print("✗ restoreConfig() before finish(): a section must put back only the keys it changed (`putBack`)")
            fflush(stdout)
            failures += 1
            return
        }
        guard let savedConfig else { return }
        try? savedConfig.write(to: Self.configURL, options: .atomic)
        try? FileManager.default.removeItem(at: configBackupFile)
        self.savedConfig = nil
    }

    func configValue(_ key: String) -> Any? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/allinoneime/config.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json[key]
    }
}

switch CommandLine.arguments.dropFirst().first {
case "--is-locked":
    print(screenIsLocked() ? "true" : "false")
    exit(0)
case "--restore-input-source":
    if let backup = try? Data(contentsOf: configBackupFile) {
        try? backup.write(to: Harness.configURL, options: .atomic)
        try? FileManager.default.removeItem(at: configBackupFile)
        print("config restored")
    }
    if let original = try? String(contentsOf: originalSourceFile, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines), !original.isEmpty, currentInputSourceID() != original {
        print(selectInputSource(original) ? "input source restored to \(original)" : "could not restore \(original)")
    }
    exit(0)
default:
    break
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let harness = Harness()
app.delegate = harness
app.run()
