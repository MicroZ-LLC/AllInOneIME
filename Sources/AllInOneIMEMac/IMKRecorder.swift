import AllInOneIMECore
import AppKit
import InputMethodKit
import os

public final class IMKRecorder: @unchecked Sendable {
    public static let shared = IMKRecorder(environment: ProcessInfo.processInfo.environment)

    public static let switchVariable = "ALLINONEIME_IMK_RECORD"
    public static var defaultFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AllInOneIME/imk-recording.jsonl")
    }

    public static let maxBytes = 50_000_000

    public let isOn: Bool
    public let format: HostCallRecording
    public let file: URL?
    private let sink: (String) -> Void
    private let started = ProcessInfo.processInfo.systemUptime
    private var last: RecordingTextInput?

    public init(environment: [String: String], sink: ((String) -> Void)? = nil) {
        let value = environment[Self.switchVariable] ?? ""
        isOn = !value.isEmpty && value != "0"
        format = HostCallRecording(keepsText: false)
        guard isOn else {
            (file, self.sink) = (nil, { _ in })
            return
        }
        if let sink {
            (file, self.sink) = (nil, sink)
        } else {
            let file = value.hasPrefix("/") ? URL(fileURLWithPath: value) : Self.defaultFile
            self.file = file
            self.sink = Self.appending(to: file)
            fieldLog.notice("IMK calls recorded to \(file.path, privacy: .public) (lengths only, no typed text)")
        }
        self.sink(format.header())
    }

    @MainActor
    public func recording(_ client: (any IMKTextInput & NSObjectProtocol)?) -> (any IMKTextInput & NSObjectProtocol)? {
        guard isOn, let client else { return client }
        if let proxy = client as? RecordingTextInput { return proxy }
        if let last, last.client === client { return last }
        let proxy = RecordingTextInput(client, recorder: self)
        last = proxy
        return proxy
    }

    @MainActor
    public func recording(sender: Any?) -> (any IMKTextInput & NSObjectProtocol)? {
        recording(sender as? (any IMKTextInput & NSObjectProtocol))
    }

    public func event(_ name: String, client: Any? = nil, _ fields: [String: HostCallRecording.Field] = [:]) {
        guard isOn else { return }
        var fields = fields
        if let app = (client as? IMKTextInput)?.bundleIdentifier() { fields["app"] = .name(app) }
        sink(format.event(name, at: now, fields))
    }

    public func event(_ event: NSEvent, handled: Bool? = nil) {
        guard isOn else { return }
        if let handled {
            sink(format.event("answered", at: now, ["handled": .bool(handled)]))
            return
        }
        switch event.type {
        case .keyDown:
            sink(format.event("keyDown", at: now, format.key(MacKeyEvents.key(event))))
        case .flagsChanged:
            let modifiers = HostCallRecording.modifierNames(MacKeyEvents.modifiers(event.modifierFlags))
            sink(
                format.event("flagsChanged", at: now, ["code": .int(Int(event.keyCode)), "mods": .name(modifiers.joined(separator: "+"))]))
        default:
            break
        }
    }

    func call(_ name: String, _ fields: [String: HostCallRecording.Field]) {
        sink(format.call(name, at: now, fields))
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime - started }

    private static func appending(to file: URL) -> (String) -> Void {
        let queue = DispatchQueue(label: "com.allinoneime.imk-recorder")
        let state = Locked<FileHandle?>(initialState: nil)
        queue.async {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
            let handle = try? FileHandle(forWritingTo: file)
            _ = try? handle?.seekToEnd()
            state.withLock { $0 = handle }
        }
        return { line in
            queue.async {
                state.withLock { handle in
                    guard let open = handle else { return }
                    guard let size = try? open.offset(), size < UInt64(maxBytes) else {
                        try? open.close()
                        handle = nil
                        return
                    }
                    try? open.write(contentsOf: Data((line + "\n").utf8))
                }
            }
        }
    }
}

final class RecordingTextInput: NSObject, IMKTextInput {
    let client: any IMKTextInput & NSObjectProtocol
    private let recorder: IMKRecorder

    init(_ client: any IMKTextInput & NSObjectProtocol, recorder: IMKRecorder) {
        (self.client, self.recorder) = (client, recorder)
        super.init()
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? { client }
    override func responds(to aSelector: Selector!) -> Bool { super.responds(to: aSelector) || client.responds(to: aSelector) }

    private typealias Field = HostCallRecording.Field

    private static func range(_ range: NSRange) -> Field { .range(location: range.location, length: range.length) }
    private static func rect(_ rect: NSRect) -> Field {
        .rect(x: Double(rect.minX), y: Double(rect.minY), width: Double(rect.width), height: Double(rect.height))
    }

    private static func text(_ value: Any?) -> String? {
        (value as? NSAttributedString)?.string ?? value as? String
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        recorder.call("insertText", ["text": .text(Self.text(string)), "replacement": Self.range(replacementRange)])
        client.insertText(string, replacementRange: replacementRange)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        recorder.call(
            "setMarkedText",
            [
                "text": .text(Self.text(string)), "selection": Self.range(selectionRange),
                "replacement": Self.range(replacementRange),
            ])
        client.setMarkedText(string, selectionRange: selectionRange, replacementRange: replacementRange)
    }

    func selectedRange() -> NSRange {
        let answer = client.selectedRange()
        recorder.call("selectedRange", ["answer": Self.range(answer)])
        return answer
    }

    func markedRange() -> NSRange {
        let answer = client.markedRange()
        recorder.call("markedRange", ["answer": Self.range(answer)])
        return answer
    }

    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        let answer = client.attributedSubstring(from: range)
        recorder.call("attributedSubstring", ["range": Self.range(range), "answer": .text(answer?.string)])
        return answer
    }

    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! {
        let answer = client.string(from: range, actualRange: actualRange)
        recorder.call("string", ["range": Self.range(range), "answer": .text(answer)])
        return answer
    }

    func length() -> Int {
        let answer = client.length()
        recorder.call("length", ["answer": .int(answer)])
        return answer
    }

    func characterIndex(
        for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
        inMarkedRange: UnsafeMutablePointer<ObjCBool>!
    ) -> Int {
        let answer = client.characterIndex(for: point, tracking: mappingMode, inMarkedRange: inMarkedRange)
        recorder.call("characterIndex", ["point": .point(x: Double(point.x), y: Double(point.y)), "answer": .int(answer)])
        return answer
    }

    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        let answer = client.attributes(forCharacterIndex: index, lineHeightRectangle: lineRect)
        recorder.call("attributes", ["index": .int(index), "line": lineRect.map { Self.rect($0.pointee) } ?? .none])
        return answer
    }

    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        let answer = client.firstRect(forCharacterRange: aRange, actualRange: actualRange)
        recorder.call(
            "firstRect",
            [
                "range": Self.range(aRange), "answer": Self.rect(answer),
                "actual": actualRange.map { Self.range($0.pointee) } ?? .none,
            ])
        return answer
    }

    func validAttributesForMarkedText() -> [Any]! { client.validAttributesForMarkedText() }

    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {
        recorder.call("overrideKeyboard", ["layout": keyboardUniqueName.map { .name($0) } ?? .none])
        client.overrideKeyboard(withKeyboardNamed: keyboardUniqueName)
    }

    func selectMode(_ modeIdentifier: String!) { client.selectMode(modeIdentifier) }
    func supportsUnicode() -> Bool { client.supportsUnicode() }

    func bundleIdentifier() -> String! {
        let answer = client.bundleIdentifier()
        recorder.call("bundleIdentifier", ["answer": answer.map { .name($0) } ?? .none])
        return answer
    }

    func windowLevel() -> CGWindowLevel { client.windowLevel() }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { client.supportsProperty(property) }
    func uniqueClientIdentifierString() -> String! { client.uniqueClientIdentifierString() }
}
