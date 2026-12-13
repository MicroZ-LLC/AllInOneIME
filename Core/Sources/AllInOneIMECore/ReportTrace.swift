import Foundation

/// The last input events, for `@reportissue` (0.7.8): what helps reproduce a problem, never what was typed. A ring of the
/// last `capacity` events, each its kind and when it happened (seconds on the session's clock, `SessionServices.uptime`),
/// kept in memory only: nothing writes it anywhere, and it goes with the process. A key is its class ("letter", never
/// which letter), a candidate its place, a command its kind (never a custom command's name), a commit its length, an AI
/// request's failure its kind (`InputSession.errorKind`). While secure input is on, or in an app with No AI
/// (`AppProfile.noAI`), nothing is kept: one "paused" stands for each such span.
public struct ReportTrace: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// The command trigger typed with nothing composed ("@": the command list opened).
        case triggerTyped
        /// Composing started (pinyin, a command's draft) or ended.
        case draftOpened, draftClosed
        case panelShown, panelHidden
        case key(KeyClass)
        /// Level one's candidates shown: how many.
        case candidatesShown(Int)
        /// A candidate picked: its place (0 the first).
        case candidatePicked(Int)
        /// A command picked or typed out: its kind (`Command.Kind`: "generate", "report" …), never its name.
        case commandPicked(String)
        /// Text put in: its length in characters.
        case commit(Int)
        case aiStarted, aiFinished
        /// An AI request failed: the error's kind ("http 429 -", "url -1001"), never a message from the server.
        case aiFailed(String)
        case frontAppChanged
        /// Secure input was on, or the app has No AI: what happened then isn't kept.
        case paused

        /// How the event reads in a report.
        public var name: String {
            switch self {
            case .triggerTyped: return "trigger typed"
            case .draftOpened: return "draft opened"
            case .draftClosed: return "draft closed"
            case .panelShown: return "panel shown"
            case .panelHidden: return "panel hidden"
            case let .key(key): return key.name
            case let .candidatesShown(count): return "candidates shown (\(count))"
            case let .candidatePicked(index): return "candidate picked (\(index + 1))"
            case let .commandPicked(kind): return "command picked (\(kind))"
            case let .commit(length): return "commit (\(length) chars)"
            case .aiStarted: return "AI request started"
            case .aiFinished: return "AI request finished"
            case let .aiFailed(kind): return "AI request failed (\(kind))"
            case .frontAppChanged: return "front app changed"
            case .paused: return "paused"
            }
        }
    }

    /// A key's class: what it is, never what it types.
    public enum KeyClass: Equatable, Sendable {
        case letter, digit, punctuation, space, enter, escape, arrow, delete, tab, other
        /// With ⌘, ⌃ or ⌥ (or ⇧ on a key that types nothing), or a modifier tapped alone: the modifiers' symbols, then the
        /// key's class ("⇧⏎", "⌘ letter", "⌥").
        case combo(String)

        public var name: String {
            switch self {
            case .letter: return "letter"
            case .digit: return "digit"
            case .punctuation: return "punctuation"
            case .space: return "space"
            case .enter: return "⏎"
            case .escape: return "Esc"
            case .arrow: return "arrow"
            case .delete: return "⌫"
            case .tab: return "⇥"
            case .other: return "other key"
            case let .combo(name): return name
            }
        }

        /// `event`'s class. A key that types is a letter, a digit, punctuation or a space by its first character (Shift is
        /// part of typing it); with ⌘, ⌃ or ⌥ it's a combo of them and that class. Any other key with a modifier, Shift
        /// too, is a combo of their symbols.
        public init(_ event: KeyEvent) {
            let base = Self.base(event)
            var held = event.modifiers.intersection([.control, .option, .command])
            if !base.typesText, event.modifiers.contains(.shift) { held.insert(.shift) }
            guard !held.isEmpty else {
                self = base
                return
            }
            let symbols = Self.symbols(held)
            self = .combo(base.isSymbol ? symbols + base.name : symbols + " " + base.name)
        }

        /// The key without its modifiers.
        private static func base(_ event: KeyEvent) -> KeyClass {
            switch event.key {
            case .enter, .keypadEnter: return .enter
            case .escape: return .escape
            case .arrow: return .arrow
            case .backspace, .forwardDelete: return .delete
            case .tab: return .tab
            case .space: return .space
            case .character:
                let typed = event.charactersIgnoringModifiers.isEmpty ? event.characters : event.charactersIgnoringModifiers
                guard let scalar = typed.unicodeScalars.first else { return .other }
                if scalar == " " { return .space }
                if CharacterSet.letters.contains(scalar) { return .letter }
                if CharacterSet.decimalDigits.contains(scalar) { return .digit }
                return .punctuation
            default:
                return .other
            }
        }

        /// A key that types text: Shift is part of what it types.
        private var typesText: Bool {
            switch self {
            case .letter, .digit, .punctuation, .space: return true
            default: return false
            }
        }

        /// A key named by its symbol ("⏎"), not by a word: joined to the modifiers' symbols without a space.
        private var isSymbol: Bool {
            switch self {
            case .enter, .escape, .delete, .tab: return true
            default: return false
            }
        }

        /// The modifiers' symbols in the Mac's order: ⌃⌥⇧⌘.
        static func symbols(_ modifiers: Modifiers) -> String {
            [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
                .filter { modifiers.contains($0.0) }.map(\.1).joined()
        }

        /// A modifier tapped alone ("⌥": the action key's tap, Shift's switch of the input language).
        public static func tap(_ kind: Key.ModifierKind) -> KeyClass {
            switch kind {
            case .control: return .combo("⌃")
            case .option: return .combo("⌥")
            case .shift: return .combo("⇧")
            case .command: return .combo("⌘")
            }
        }
    }

    public struct Entry: Equatable, Sendable {
        public var event: Event
        /// When, in seconds on the session's clock.
        public var time: TimeInterval

        public init(_ event: Event, at time: TimeInterval) {
            self.event = event
            self.time = time
        }
    }

    /// The most events kept: the oldest go first.
    public static let capacity = 50

    /// Oldest first.
    public private(set) var entries: [Entry] = []
    /// The entries as they were when the command trigger was last typed (`triggerTyped`, `markTrigger`): what led to it,
    /// kept apart from the ring so the command's own typing after it, however long, can't push them out. Nil: no trigger
    /// typed since the trace began.
    private var beforeTrigger: [Entry]?

    public init() {}

    /// Keeps `event`, the oldest going past `capacity`. "paused" only once for a span: again only after another event.
    public mutating func record(_ event: Event, at time: TimeInterval) {
        if event == .paused, entries.last?.event == .paused { return }
        if event == .triggerTyped { markTrigger() }
        entries.append(Entry(event, at: time))
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }

    /// The command trigger typed: the entries so far are what led to it (`lines(at:beforeTrigger:)`). Where nothing is
    /// kept ("paused") the trigger itself isn't either.
    mutating func markTrigger() { beforeTrigger = entries }

    public mutating func clear() { (entries, beforeTrigger) = ([], nil) }

    /// The events as a report lists them, oldest first, at `now` (seconds on the same clock): how long before `now`,
    /// then the event; a run of the same event is one line with how many ("-12.3s letter ×5"). `beforeTrigger`: those
    /// before the trigger was last typed, as they were then (a report started by typing its command: what led to it, not
    /// the typing of it, which can't push them out); all of them when none was.
    public func lines(at now: TimeInterval, beforeTrigger: Bool = false) -> [String] {
        let kept = beforeTrigger ? self.beforeTrigger ?? entries : entries
        var lines: [String] = []
        var run: (entry: Entry, count: Int)?
        func flush() {
            guard let (entry, count) = run else { return }
            let ago = String(format: "-%.1fs", max(0, now - entry.time))
            lines.append("\(ago) \(entry.event.name)" + (count > 1 ? " ×\(count)" : ""))
        }
        for entry in kept {
            if let current = run, current.entry.event == entry.event {
                run?.count += 1
            } else {
                flush()
                run = (entry, 1)
            }
        }
        flush()
        return lines
    }
}

/// The trace every field's session records into (`SessionServices.reportTrace`): one for the process on the Mac, so a
/// report sees what happened in the app before (the front app changed). Memory only; `clear` empties it.
public final class ReportTraceRecorder: Sendable {
    private struct State {
        var trace = ReportTrace()
        /// Whether the session's panel was last told shown, the app last focused, the modifier down alone (a tap's start).
        var panelShown = false
        var app: String?
        var modifierDown: Key.ModifierKind?
        /// The panel was shown when the trigger was last typed: the shell kept its picture (`ReportPicture.keepPanel`).
        var pictureKept = false
    }

    private let state = Locked(initialState: State())

    /// The process's: every field's session on the Mac records into it.
    public static let shared = ReportTraceRecorder()

    public init() {}

    public var trace: ReportTrace { state.withLock(\.trace) }

    public func record(_ event: ReportTrace.Event, at time: TimeInterval) {
        state.withLock { $0.trace.record(event, at: time) }
    }

    public func clear() { state.withLock { $0 = State() } }

    /// The panel told shown (true) or hidden at `time`: an event when that changes, unless `paused` (it's still followed).
    func panel(shown: Bool, at time: TimeInterval, paused: Bool) {
        state.withLock { state in
            guard state.panelShown != shown else { return }
            state.panelShown = shown
            if !paused { state.trace.record(shown ? .panelShown : .panelHidden, at: time) }
        }
    }

    /// A field of `app` took the focus at `time`: an event when the app is another than the last one's, unless `paused`.
    func focused(_ app: String?, at time: TimeInterval, paused: Bool) {
        state.withLock { state in
            defer { state.app = app }
            guard let last = state.app, last != app, !paused else { return }
            state.trace.record(.frontAppChanged, at: time)
        }
    }

    /// The modifiers changed: `key` went down or up, `down` those held now. A modifier pressed and let go with no other
    /// key between is a tap (`KeyClass.tap`), kept unless `paused`.
    func modifiers(_ key: Key, down: Modifiers, at time: TimeInterval, paused: Bool) {
        state.withLock { state in
            let held = down.intersection([.shift, .control, .option, .command])
            let tapped = state.modifierDown
            state.modifierDown = nil
            guard let kind = key.modifierKind else { return }
            if held == Self.modifier(kind) {
                state.modifierDown = kind
            } else if held.isEmpty, tapped == kind, !paused {
                state.trace.record(.key(.tap(kind)), at: time)
            }
        }
    }

    /// The command trigger typed at `time` (kept unless `paused`; what led to it kept either way: `markTrigger`): whether
    /// the panel is shown, before the command list takes its place, for the shell to keep its picture (not while `paused`).
    func triggered(at time: TimeInterval, paused: Bool) -> Bool {
        state.withLock { state in
            if paused { state.trace.markTrigger() } else { state.trace.record(.triggerTyped, at: time) }
            state.pictureKept = state.panelShown && !paused
            return state.pictureKept
        }
    }

    /// Whether the panel's picture was kept as the trigger was last typed (`triggered`).
    var pictureKept: Bool { state.withLock(\.pictureKept) }

    /// A key went down: a modifier held now isn't tapped alone.
    func keyDown() { state.withLock { $0.modifierDown = nil } }

    private static func modifier(_ kind: Key.ModifierKind) -> Modifiers {
        switch kind {
        case .shift: return .shift
        case .control: return .control
        case .option: return .option
        case .command: return .command
        }
    }
}
