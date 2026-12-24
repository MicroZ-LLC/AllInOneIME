import AllInOneIMETestSupport
import AppKit
import InputMethodKit

enum HostProfile: String, CaseIterable, Sendable, CustomStringConvertible {
    case nstextview
    case chromium
    case electron
    case tellsnothing
    case webkit
    case qt

    var description: String { rawValue }

    var app: String {
        switch self {
        case .nstextview: "com.apple.TextEdit"
        case .chromium: "com.google.Chrome"
        case .electron: "com.tinyspeck.slackmacgap"
        case .tellsnothing: "com.tencent.xinWeChat"
        case .webkit: "com.apple.Safari"
        case .qt: "com.tdesktop.Telegram"
        }
    }

    var isChromium: Bool { self == .chromium || self == .electron }
    var isElectron: Bool { self == .electron }
    var tellsLength: Bool { self == .nstextview }
    var clickCommitsMarkedText: Bool { isChromium || self == .qt }
    var blurDropsComposition: Bool { isChromium || self == .webkit }
    var tellsWhenEmptied: Bool { self == .nstextview || self == .webkit || self == .qt }
}

final class ProfiledTextClient: NSObject, IMKTextInput {
    let profile: HostProfile

    struct State: Equatable {
        var text = ""
        var selection = NSRange(location: 0, length: 0)
        var marked: NSRange?
    }

    private(set) var state = State()
    private var stale: State?
    private var undoStack: [State] = []
    var focused = true
    private var leftoverMarked: NSRange?
    private(set) var calls: [String: Int] = [:]
    var latency: [String: TimeInterval] = [:]
    private(set) var spent: TimeInterval = 0
    var garbageEvery = 0
    var random = HostStress.SplitMix(seed: 1)

    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    static let window = CGRect(x: 100, y: 80, width: 1200, height: 780)
    static let lineOrigin = CGPoint(x: 160, y: 600)
    static let characterWidth: CGFloat = 8, lineHeight: CGFloat = 18
    static let fixedCaret = CGRect(x: 300, y: 300, width: 1, height: 18)

    init(_ profile: HostProfile, text: String = "", selection: NSRange? = nil, marked: NSRange? = nil) {
        self.profile = profile
        super.init()
        state = State(text: text, selection: selection ?? NSRange(location: (text as NSString).length, length: 0), marked: marked)
    }

    var doc: String {
        guard let marked = state.marked else { return state.text }
        return (state.text as NSString).replacingCharacters(in: marked, with: "")
    }

    var markedText: String? {
        state.marked.map { (state.text as NSString).substring(with: $0) }
    }

    func resetCalls() { (calls, spent) = ([:], 0) }

    private func count(_ name: String) {
        calls[name, default: 0] += 1
        spent += latency[name] ?? 0
    }

    private func garbled<T>(_ told: T, _ garbage: [T]) -> T {
        guard garbageEvery > 0, random.next(below: garbageEvery) == 0 else { return told }
        return random.pick(garbage)
    }

    func beginTurn() {
        if profile.isChromium { stale = state }
    }

    func endTurn() { stale = nil }

    private var told: State { stale ?? state }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        count("insertText")
        inserts.append(Self.plain(string))
        leftoverMarked = nil
        guard focused else { return }
        let text = Self.plain(string)
        let range: NSRange
        if replacementRange.location != NSNotFound, NSMaxRange(replacementRange) > length(of: state), profile == .qt {
            range = state.marked ?? state.selection
        } else if replacementRange.location != NSNotFound {
            guard NSMaxRange(replacementRange) <= length(of: state) else { return }
            range = replacementRange
        } else {
            range = state.marked ?? state.selection
        }
        change { state in
            state.text = (state.text as NSString).replacingCharacters(in: range, with: text)
            state.marked = nil
            state.selection = NSRange(location: range.location + (text as NSString).length, length: 0)
        }
    }

    private(set) var marks: [String] = []
    private(set) var inserts: [String] = []

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        count("setMarkedText")
        marks.append(Self.plain(string))
        leftoverMarked = nil
        guard focused else { return }
        let text = Self.plain(string)
        let range: NSRange
        if replacementRange.location != NSNotFound {
            guard NSMaxRange(replacementRange) <= length(of: state) else { return }
            range = replacementRange
        } else {
            range = state.marked ?? state.selection
        }
        let length = (text as NSString).length
        change { state in
            state.text = (state.text as NSString).replacingCharacters(in: range, with: text)
            if length == 0 {
                state.marked = nil
                state.selection = NSRange(location: range.location, length: 0)
            } else {
                state.marked = NSRange(location: range.location, length: length)
                let at = min(max(selectionRange.location, 0), length)
                state.selection = NSRange(location: range.location + at, length: min(selectionRange.length, length - at))
            }
        }
    }

    func selectedRange() -> NSRange {
        count("selectedRange")
        let answer = profile == .tellsnothing ? NSRange(location: NSNotFound, length: NSNotFound) : told.selection
        let end = length(of: told)
        return garbled(answer, [NSRange(location: end + 10, length: 2), NSRange(location: 0, length: end + 100),
                                NSRange(location: NSNotFound, length: 0), NSRange(location: Int(Int32.max), length: 0)])
    }

    func markedRange() -> NSRange {
        count("markedRange")
        guard profile != .tellsnothing, let marked = told.marked ?? leftoverMarked else {
            return garbled(NSRange(location: NSNotFound, length: 0), [NSRange(location: 0, length: 5)])
        }
        return garbled(marked, [NSRange(location: NSNotFound, length: 0), NSRange(location: length(of: told), length: 3)])
    }

    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        count("substring")
        let text = garbled(substring(range), [nil, "", "garbage 😀", String(repeating: "x", count: max(range.length, 0) % 1000 + 7)])
        return text.map { NSAttributedString(string: $0) }
    }

    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! {
        count("string")
        return substring(range)
    }

    func length() -> Int {
        count("length")
        return garbled(profile.tellsLength ? length(of: told) : 0, [length(of: told) + 50, Int(Int32.max), 0])
    }

    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }

    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        count("attributes")
        let at = profile == .qt ? told.selection.location : told.marked?.location ?? told.selection.location
        let rect = caretRect(at: at)
        lineRect?.pointee = rect == .zero ? rect : CGRect(x: rect.minX, y: rect.minY - rect.height, width: 1, height: rect.height)
        return [:]
    }

    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        count("firstRect")
        guard aRange.location != NSNotFound else { return .zero }
        if profile == .qt { return caretRect(at: told.selection.location) }
        let rect = caretRect(at: aRange.location)
        return rect == .zero ? rect : CGRect(x: rect.minX, y: rect.minY, width: Self.characterWidth * CGFloat(max(aRange.length, 0)),
                                             height: rect.height)
    }

    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }

    func bundleIdentifier() -> String! {
        count("bundleIdentifier")
        return profile.app
    }

    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "host-scenario-\(profile.rawValue)" }

    private func substring(_ range: NSRange) -> String? {
        guard range.location != NSNotFound, range.length != NSNotFound, range.location >= 0, range.length >= 0 else { return nil }
        let view = told, total = length(of: view)
        let text = view.text as NSString
        switch profile {
        case .nstextview:
            guard range.location <= total else { return nil }
            let cut = NSRange(location: range.location, length: min(range.length, total - range.location))
            return text.substring(with: cut)
        case .chromium, .electron:
            let caret = view.selection.location
            let window = NSRange(location: max(0, caret - 100), length: min(total, caret + 100) - max(0, caret - 100))
            guard range.location >= window.location, NSMaxRange(range) <= NSMaxRange(window) else { return nil }
            return text.substring(with: range)
        case .webkit:
            guard NSMaxRange(range) <= total else { return nil }
            return text.substring(with: range)
        case .qt:
            let caret = view.selection.location
            let window = NSRange(location: max(0, caret - 1024), length: min(total, caret + 1024) - max(0, caret - 1024))
            let part = NSIntersectionRange(range, window)
            return part.length > 0 ? text.substring(with: part) : nil
        case .tellsnothing:
            return nil
        }
    }

    private func caretRect(at index: Int) -> CGRect {
        if profile == .tellsnothing { return Self.fixedCaret }
        if profile.isChromium, stale != nil, told.marked == nil {
            return CGRect(x: Self.window.minX, y: Self.window.maxY, width: 0, height: 0)
        }
        let at = min(max(index, 0), length(of: told))
        return CGRect(x: Self.lineOrigin.x + Self.characterWidth * CGFloat(at), y: Self.lineOrigin.y, width: 1, height: Self.lineHeight)
    }

    func moveCaret(to offset: Int) {
        let at = min(max(offset, 0), length(of: state))
        state.selection = NSRange(location: at, length: 0)
    }

    func appSelectsAll() {
        state.selection = NSRange(location: 0, length: length(of: state))
    }

    func isInsideMarkedText(_ offset: Int) -> Bool {
        guard let marked = state.marked else { return false }
        return offset >= marked.location && offset <= NSMaxRange(marked)
    }

    func finishComposingText() {
        guard let marked = state.marked else { return }
        change { state in
            state.marked = nil
            state.selection = NSRange(location: NSMaxRange(marked), length: 0)
        }
    }

    func resign() {
        if profile.blurDropsComposition { finishComposingText() }
        focused = !profile.blurDropsComposition
    }

    func deactivated() { focused = false }

    func becomeFocused() { focused = true }

    func clear() {
        if profile.isChromium { leftoverMarked = state.marked }
        change { state in state = State() }
    }

    func appTypes(_ text: String) {
        guard focused else { return }
        let range = state.selection
        change { state in
            state.text = (state.text as NSString).replacingCharacters(in: range, with: text)
            state.selection = NSRange(location: range.location + (text as NSString).length, length: 0)
        }
    }

    func appDeletesBackward() {
        guard focused else { return }
        let text = state.text as NSString
        var range = state.selection
        if range.length == 0 {
            guard range.location > 0 else { return }
            range = text.rangeOfComposedCharacterSequence(at: range.location - 1)
        }
        change { state in
            state.text = text.replacingCharacters(in: range, with: "")
            state.selection = NSRange(location: range.location, length: 0)
            if let marked = state.marked, NSMaxRange(marked) > (state.text as NSString).length { state.marked = nil }
        }
    }

    func appMovesCaret(by delta: Int) {
        guard focused else { return }
        moveCaret(to: state.selection.location + delta)
    }

    func undo() {
        guard focused else { return }
        let text = doc
        while let last = undoStack.popLast() {
            guard last.marked == nil, last.text != text else { continue }
            state = last
            return
        }
    }

    private func change(_ body: (inout State) -> Void) {
        undoStack.append(state)
        body(&state)
    }

    private func length(of view: State) -> Int { (view.text as NSString).length }

    private static func plain(_ value: Any?) -> String {
        if let attributed = value as? NSAttributedString { return attributed.string }
        return value as? String ?? ""
    }
}
