import Foundation

/// What a text field's session hears (`InputSession.handle`): from the shell (keys, the focus, a click in the panel) and
/// from its own work, which the shell hands back on the session's thread (`task`, `timer`).
public enum SessionEvent: Sendable {
    /// A key went down in the field, with what the field says around it (`FieldContext`).
    case key(KeyEvent, FieldContext)
    /// The modifier keys changed (the application sees them too).
    case modifiers(ModifierChange, FieldContext)
    /// The field took the focus.
    case focus(FieldInfo)
    /// The field lost the focus: pinyin not yet confirmed goes (#116), the rest of what's pending goes in, running
    /// requests stop.
    case blur
    /// The app wants what's pending in now (a click elsewhere in it): what is composed and not yet confirmed (pinyin)
    /// goes, not in (#116).
    case commit
    /// The app cancelled the composition (IMK's `cancelComposition`): nothing pending goes in, the draft goes, the panel
    /// with it.
    case cancel
    /// A mouse button went down outside the input method's own windows (anywhere: in this field, another one, another
    /// app): with nothing marked in the field, no app tells the input method of a click. The user is leaving what is
    /// being typed: as `cancel`, nothing of it goes in (the pinyin, a draft), and the panel goes (the owner,
    /// 2026-11-15; contract v1.4). A click on the panel is `pick`, never this.
    case pointerDown
    /// A row of the candidate panel clicked (its index in `PanelModel.rows`: the session picks its `choice`); its list
    /// scrolled by `steps` rows (down positive; 0: the wheel or trackpad moved over it short of a row, or scrolled a
    /// conversation in it). Each wheel event over the panel is told: the wheel used there moved no caret in the field
    /// (`InputSession.caretMayHaveMoved`).
    case pick(Int)
    case scroll(Int)
    /// A row of the candidate panel right-clicked (its index in `PanelModel.rows`): its candidate deleted, as ⌃⌦ deletes
    /// the highlighted one (`Composer.deleteCandidate`). Nothing on clipboard history's rows, suggestions', or a row that
    /// isn't a candidate.
    case delete(Int)
    /// One of where a conversation can go on (`PanelModel.handoff`) clicked, by its place (one-based): it goes on there as
    /// its ⌥digit does (`Composer.handOff(digit:)`). `0`: the conversation's button (`PanelModel.Chat.continueButton`),
    /// ⌘⏎'s first without the list.
    case handoff(Int)
    /// The panel's line of input clicked, at the boundary between its text's characters nearest the click (an index into
    /// `PanelModel.Input.text`, 0 … its count): the caret in the pinyin goes to the letter boundary nearest it
    /// (`Composer.placeCaret(atIndex:)`). Nothing where the line has no caret to place.
    case placeCaret(Int)
    /// Part of a conversation's message on the panel dragged over (`ChatTextSelection`: its row in `PanelModel.rows`, the
    /// part, what ⌘C copies), or nil: a click on the panel took it away (`Composer.selectChatText`, `clearChatSelection`).
    case selectText(ChatTextSelection?)
    /// The clipboard as `SessionOutput.readClipboard` asked for it, for the draft's request `id` (below 0: clipboard
    /// history's, whose image row needs only that there is one).
    case clipboard(ClipboardContent, id: Int)
    /// Clipboard history changed while its panel may show (the Mac: a copy made just before ⌃V, read and kept off the main
    /// thread after the panel opened): its rows anew (`InputSession.clipboardHistoryChanged`).
    case clipboardHistoryChanged
    /// What the field says as `SessionOutput.readField` asked for it (its `id`: autocomplete's pause, or below 0 coding
    /// mode's): whether secure input is on, the selection, the text around the caret (what wasn't read,
    /// `FieldContext.read`, counts as unknown), for the focus it was asked in (`focus`, `SessionOutput.readField`'s; nil:
    /// the shell doesn't say, and it counts as the field that has the focus now). One for a field that has lost the
    /// focus since is dropped: what it says is another field's (whether it is a password field, too).
    case field(FieldContext, id: Int, focus: Int? = nil)
    /// Whether the field that had the focus when `SessionOutput.readPasswordField` asked (`focus`, its count) is a
    /// password field where secure input isn't on; nil: the shell couldn't tell (the Mac: no Accessibility, nothing
    /// focused, no answer in time, the focused element not the app's being typed in), unknown, never none. One for a
    /// field that has lost the focus since is dropped.
    case passwordField(Bool?, focus: Int)
    /// What the shell read of the conversation the field is in, as `SessionOutput.readConversation` asked for it, for the
    /// focus it was asked in (`focus`): the field's language may be chosen from it (`AutoLanguage`). One for a field that
    /// has lost the focus since is dropped.
    case conversation(ConversationRead, focus: Int)
    /// The selection read after the "@" key (`SessionOutput.readSelection`, its `id`); nil: none, or the read gave up. A key
    /// parked for it is done then (`Composer.parkedForSelection`). One the draft no longer waits for (the field lost the
    /// focus, the draft ended, a key settled it as none) is dropped.
    case selection(Composer.Selection?, id: Int)
    /// What the session's work answers (`SessionTasks`).
    case task(TaskID, TaskUpdate)
    /// A timer the session started (`SessionOutput.startTimer`) went off.
    case timer(TimerID)
    /// Voice input, as the shell records it (`PlatformAction.startVoice`).
    case voice(VoiceUpdate)
    /// The settings changed: applied now (a shell that doesn't read them again on every key).
    case configChanged
    /// Autocomplete's suggestion (`SessionOutput.ghost`, its text) couldn't be shown: no room for its text after the caret
    /// (the field's edge, the screen's). It ends unseen, and Tab is the app's.
    case ghostNotShown(String)
    /// The field's session ends: nothing more comes, unless the field takes the focus again (it starts over then).
    case close
}

/// What the session answers an event with: whether it took a key (false: the application gets it too), and what the shell
/// does, in order.
public struct SessionResponse: Equatable, Sendable {
    public var handled: Bool
    public var outputs: [SessionOutput]

    public init(handled: Bool = true, outputs: [SessionOutput] = []) {
        self.handled = handled
        self.outputs = outputs
    }
}

/// What the shell does for the session, to the field and on the screen.
public enum SessionOutput: Equatable, Sendable {
    /// Text in at the caret (in a terminal, text with line breaks as a paste where the shell
    /// can paste).
    case commit(String)
    /// Text in once the key being answered is done, in the field of the key (`Composer.Effect.commitAfterKey`).
    case commitAfterKey(String)
    /// Text in place of `range` (UTF-16; nil: what is selected), never as a paste: a result over the selection a command
    /// worked on, a row in the token's place (after `checkNextReplace`).
    case replace(String, range: Range<Int>?)
    /// The next `replace` only where its range still holds what the session expects there, read back just before
    /// (`ReplacementCheck`); else what a plain insertion would put in goes in at the caret instead.
    case checkNextReplace(ReplacementCheck)
    /// What follows, up to the next `commit` or `replace`, puts in a suggestion row the key being answered took (Tab,
    /// Return, keypad Enter); nothing follows for a row that adds nothing. The key is the input method's: a shell whose
    /// app may act on the key as well (Chromium's, where what goes in during the key is a replacement, one character or
    /// none) puts the row in so the app doesn't.
    case rowByKey
    /// The rows took the key being answered, and it puts nothing in: ↓ or ↑ moved the choice, → or Esc hid them (whatever
    /// a word Code held does with it follows). The key is the input method's: a shell whose app may act on such a key as
    /// well (Chromium's, where nothing goes in during it: Slack's composer moved its caret, or the focus, on ↑) keeps it
    /// from doing so, the field's text and its caret as they are (0.6.7.3).
    case rowsTookKey
    /// `text` typed out like a person typing (`Config.typeOut`).
    case typeOut(String)
    /// The caret `back` UTF-16 units into `inserted`, the text just put in (a snippet's `{cursor}`); once typed out, if it is.
    case moveCaret(back: Int, after: String?)
    /// The candidate panel as `model`; nil: nothing of the session's to show (hidden, unless the shell has something of
    /// its own there, Translate as You Type's chip).
    case panel(PanelModel?)
    /// A notice, with nothing else shown: on its own near the caret (the panel shows it otherwise).
    case notice(String)
    /// A notice for the field being typed in now, else on its own near the pointer: this field is no longer the one it
    /// was meant for (a save that came back after the field was left). `endingHere`: the progress notice to take down here.
    case noticeElsewhere(String, long: Bool, endingHere: String?)
    /// Open a file, a folder, an app or a web address.
    case open(String)
    /// Open a background agent's session (`@tasks`).
    case openAgent(String)
    /// Open the settings, at `place` (nil: as they open).
    case openSettings(SettingsPlace?)
    /// `text` on the clipboard.
    case copy(String)
    /// Read the clipboard for request `id`, once the key is answered (the system may ask first) and never during secure
    /// input; it comes back as `SessionEvent.clipboard`.
    case readClipboard(id: Int)
    /// Type with the keyboard layout of the input language now (`Composer.inputLanguage`).
    case keyboardLayout
    /// `SessionEvent.timer(id)` after `seconds`.
    case startTimer(TimerID, after: TimeInterval)
    /// Read what the field says now (secure input, the selection, the text around the caret: up to
    /// `Autocomplete.beforeLimit` characters before it and `Autocomplete.afterLimit` after it; for an `id` below 0, coding
    /// mode's words once typing paused, `ReplyContext.Limits.fieldBefore` and `fieldAfter`), never during secure input,
    /// and hand it back as `SessionEvent.field` with `id` and `focus` (the field that has the focus now, by its count:
    /// the answer is dropped once another has it). A shell that can't read it answers with nothing read.
    case readField(id: Int, focus: Int)
    /// Read whether the field that has the focus is a password field where secure input isn't on, off the session's
    /// thread (the Mac asks Accessibility, which may take a quarter of a second: no key waits for it), and hand it back
    /// as `SessionEvent.passwordField` with `focus`. Asked as a field takes the focus (`InputSession.passwordFieldFocused`),
    /// or with the first key or modifier change that comes for another field than the one told (`anotherField`), once a
    /// field, never while secure input is on. A shell that can't tell answers nil. A shell must answer: until it
    /// does, no command reads the field (its selection, the text around the caret: `InputSession.fieldMayNotBeRead`).
    case readPasswordField(focus: Int)
    /// Read `parts` of the conversation the field that has the focus is in (`ConversationRead`: its window's title, the
    /// text before the caret, its last messages), off the session's thread and within a moment (the Mac: Accessibility,
    /// never asked for from here), never during secure input or of a password field, and hand it back as
    /// `SessionEvent.conversation` with `focus`. A shell that can't read a part leaves it nil; one that can't read any
    /// may answer nothing.
    case readConversation(focus: Int, parts: ConversationRead.Parts)
    /// Read the selection off the session's thread, as the key couldn't (`FieldContext.selectionFollows`: the Mac's
    /// Accessibility, a quarter of a second a call), and hand it back as `SessionEvent.selection` with `id`. No key waits
    /// for it: one the list takes meanwhile is parked until it lands (`Composer.parkedForSelection`).
    case readSelection(id: Int)
    /// Autocomplete's suggestion (`Autocomplete`): `text` in gray right after the caret (where the caret can't be placed,
    /// a line of the candidate panel), until the next one; nil: none. Shown again as the caret moves (typed along).
    case ghost(String?)
    /// What only some platforms can do.
    case platform(PlatformAction)
}

/// What a row put in in the token's place (0.6.7.1 §1) must take out: its range is where the field said the token was
/// with a key, and the field may have changed since (a click elsewhere it doesn't tell the input method of, a page that
/// tells its selection late, text dragged in), so the shell reads the range back first and replaces it only where it
/// holds `expected` (the token as typed; without the word Code held, taken out just before). Anywhere else, or where it
/// reads back nothing, `otherwise` goes in at the caret, as a plain insertion would put the row in (nothing where it's
/// empty).
public struct ReplacementCheck: Equatable, Sendable {
    public var expected: String
    public var otherwise: String

    public init(expected: String, otherwise: String) {
        self.expected = expected
        self.otherwise = otherwise
    }

    /// `text` in place of `range` where `read` gives `expected` there (true); else `otherwise` inserted at the caret,
    /// unless it's empty (false). What a shell does for `SessionOutput.checkNextReplace` and the `replace` after it.
    @discardableResult
    public func apply(_ text: String, range: Range<Int>, read: (Range<Int>) -> String?, replace: (String, Range<Int>) -> Void,
                      insert: (String) -> Void) -> Bool {
        guard read(range) == expected else {
            if !otherwise.isEmpty { insert(otherwise) }
            return false
        }
        replace(text, range)
        return true
    }
}

/// What a session asks of the platform that not every one can do; one that can't answers as if it failed.
public enum PlatformAction: Equatable, Sendable {
    /// Record and recognize speech in `language` for dictation `id` (`SessionEvent.voice`); stop it and deliver the final
    /// transcript; stop it and drop the result.
    case startVoice(id: Int, language: Language)
    case stopVoice(id: Int)
    case cancelVoice(id: Int)
    /// The app's own paste key, once the key being answered is done, posted marked as the input method's own so it goes
    /// through (clipboard history's image on the clipboard, and ⌃V again: `ClipboardHistoryServices.canPassPasteKey`):
    /// on the Mac ⌘V in an app, ⌃V in a terminal (Claude Code pastes an image on it; vim and the shell have their ⌃V).
    case passPasteKey
    /// A kept image (`ClipboardHistoryImage.id`) pasted: put on the clipboard and the app's paste key posted, the clipboard
    /// put back after; where the key can't be posted, left on the clipboard for the user's own paste (0.6.8.2).
    case pasteImage(id: String)
    /// This week's stats as a picture on the clipboard (`@stats`'s ⌘C): the card the settings page copies, as it is set
    /// there (the user's own command names hidden or not).
    case copyWeekStatsImage
    /// `@reportissue`'s screenshot (`ReportPicture`): the panel kept as it is, the command trigger being typed; the picture
    /// put on the clipboard just before the page opens.
    case reportPicture(ReportPicture)
    /// Caps Lock's lock (its light, capitals) turned on or off: a press of Caps Lock, the switch key (`Config.switchKey`),
    /// switched the input language instead, so the lock its press turned on is turned off again. On the Mac through IOKit.
    case setCapsLock(Bool)
}

/// What a shell does for `@reportissue`'s screenshot (0.7.8, `PlatformAction.reportPicture`). Never a prompt for a
/// permission: without screen recording's, only the input method's own panel is taken.
public enum ReportPicture: Equatable, Sendable {
    /// The command trigger is being typed: keep a picture of the panel as it is now, in memory (none shown: none kept,
    /// the one before goes).
    case keepPanel
    /// Put the picture on the clipboard: the panel's kept (`panel`, when there is one), else the front window's (only
    /// with screen recording allowed).
    case copy(panel: Bool)
}

/// Dictation `id`, as the platform hears it.
public enum VoiceUpdate: Equatable, Sendable {
    case text(String, id: Int)
    case finished(String, id: Int)
    case failed(String, id: Int)
}

/// A timer of the session's (`SessionOutput.startTimer`): a newer one of a kind makes the older one's firing do nothing.
public enum TimerID: Hashable, Sendable {
    /// The notice up now expires.
    case notice(Int)
    /// The voice key has been held long enough to dictate.
    case voiceHold(Int)
    /// Hands-free dictation (its id) may have heard no new words for `Composer.voiceSilenceLimit`.
    case voiceSilence(Int)
    /// Hands-free dictation (its id) has gone on for its limit in all (`Config.voiceLimitMinutes`).
    case voiceLimit(Int)
    /// Autocomplete's pause is over (`Autocomplete.Route.pause`): its suggestion may be asked for.
    case autocomplete(Int)
    /// Suggestions' (`InputSession+Suggestions.swift`): Shift held long enough to turn Translate as You Type on or off, a
    /// pause before a query is asked again, a list's refresh (or its back-off or pause) due.
    case suggestions(SuggestionsTimer)
    /// The conversation the field is in read again (`AutoLanguage`): after a click or a key the app took, it may be
    /// another one in the same field (another channel).
    case autoLanguage(Int)
    /// `@reportissue`'s draft (its request) had its time (`Composer.ReportStep.deadline`).
    case reportDraft(Int)
}

/// A timer of suggestions' (`TimerID.suggestions`), counted: an older one of a kind does nothing.
public enum SuggestionsTimer: Hashable, Sendable {
    /// The long press of Shift half way (its hint), then long enough to turn Translate as You Type on or off.
    case holdHint(Int)
    case hold(Int)
    case query(Int)
    case refresh(Int)
    /// A pause in typing in Code: the field's words read again (`SessionOutput.readField`).
    case words(Int)
}

/// The modifier keys changed: `key` the one that did (`.modifier(kind, side)`), `modifiers` those down now with their
/// sides (fn as `.function`, where there is one: the Mac's voice key, and the long press of Shift minds it), `timestamp` when (seconds),
/// `late` how long ago that was when the shell got it (the pointer is asked later: it looks back that much further).
public struct ModifierChange: Equatable, Sendable {
    public var key: Key
    public var modifiers: Modifiers
    public var timestamp: TimeInterval
    public var late: TimeInterval

    public init(key: Key, modifiers: Modifiers, timestamp: TimeInterval, late: TimeInterval = 0) {
        self.key = key
        self.modifiers = modifiers
        self.timestamp = timestamp
        self.late = late
    }
}

/// The text field a session is in, as the shell tells it when the field takes the focus.
public struct FieldInfo: Equatable, Sendable {
    /// The app (its bundle id on the Mac): its own settings (`AppProfile`).
    public var app: String?
    /// A terminal: it runs every line it is given, pastes on ⌘V itself, tells nothing of its text.
    public var terminal: Bool
    /// A password field (Windows' `IS_PASSWORD` scope): nothing is composed or sent. (The Mac tells secure input per key,
    /// `FieldContext.secure`, and anywhere, `SessionServices.secureInputActive`; a password field where it isn't on, in
    /// `FieldContext.field`: `FieldContext.Parts.passwordField`.)
    public var secure: Bool

    public init(app: String? = nil, terminal: Bool = false, secure: Bool = false) {
        self.app = app
        self.terminal = terminal
        self.secure = secure
    }

    /// Whether the field's text stays on this device: a terminal's (its text isn't being edited), or any field of a
    /// password manager's (`PasswordManagers`), whatever the field says of itself (0.7.5). There a command starts as it
    /// does in a terminal: no selection, nor the text around the caret, nor the web page is read for it; what is typed
    /// after the command is sent as usual. The one check on the Mac and on Windows.
    public var textStaysHere: Bool { terminal || PasswordManagers.contains(app) }

    /// Whether the app tells nothing of its fields to the shell's check for a password field (the Mac: Accessibility tells
    /// no focused element), while the text input protocol reads the selection fine (`appsTellingNoField`). The answer
    /// there is always unknown (`InputSession.PasswordField.unknown`), which, with secure input off, counts as none for
    /// a command's reads of the field (`InputSession.fieldMayNotBeRead`); a field told to be a password field stays one.
    public var tellsNoField: Bool { app.map { Self.appsTellingNoField.contains($0.lowercased()) } ?? false }

    /// The apps that tell no field (`tellsNoField`), by bundle id in small letters: WeChat 4.2 (`com.tencent.xinWeChat`),
    /// where "@" and the command trigger would otherwise never take the selection (0.7.6).
    static let appsTellingNoField: Set<String> = ["com.tencent.xinwechat"]

    /// Whether the app is a Chromium browser (`ChromiumBrowsers`: Chrome, Edge, Brave, Arc …), which builds its pages'
    /// accessibility tree only for an assistive app: while it is asleep the shell can't tell whether a page's field is a
    /// password field (unknown), and its read of the window wakes it and reads nothing unless the focused element is
    /// surely none (the Mac's `FrontContextReader`). There unknown doesn't keep the window from being asked for
    /// (`InputSession.frontMayBeRead`); the selection and the text around the caret still aren't read.
    public var chromiumBrowser: Bool { app.map(ChromiumBrowsers.contains) ?? false }

    /// Whether `other` is this field as far as either tells: the same app's, a terminal's or not. Not by `secure`, which
    /// is what is told of a field (a password field), not which one it is.
    func isSameField(as other: FieldInfo) -> Bool { app == other.app && terminal == other.terminal }
}

/// What the field says when a key goes down, read by the shell before it hands the key on: the core never asks the field
/// in the middle of a key. A shell where reading is cheap reads it all; one where it isn't reads what the key may need
/// (`InputSession.fieldWants`). What wasn't read (`read`) counts as unknown.
public struct FieldContext: Equatable, Sendable {
    public struct Parts: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let secure = Parts(rawValue: 1 << 0)
        public static let selectedRange = Parts(rawValue: 1 << 2)
        public static let selection = Parts(rawValue: 1 << 3)
        public static let beforeCaret = Parts(rawValue: 1 << 4)
        public static let text = Parts(rawValue: 1 << 5)
        /// Whether the field is a password field where secure input isn't on (the Mac: one Accessibility tells is an
        /// `AXSecureTextField`), told in `field`'s `secure` (one the shell couldn't tell, `passwordFieldUnknown`): asked
        /// once a field, where suggestions may show or a command starts ("@", `@reply`'s key: the field is read for a
        /// command only once it is told none, `InputSession.fieldMayNotBeRead`).
        public static let passwordField = Parts(rawValue: 1 << 6)
        public static let all: Parts = [.secure, .selectedRange, .selection, .beforeCaret, .text, .passwordField]
    }

    /// What is right before the caret, as the field tells it.
    public enum BeforeCaret: Equatable, Sendable {
        /// It doesn't say: no caret, nothing read back (a terminal).
        case unknown
        /// Nothing: a selection, or the caret at the start.
        case nothing
        /// The character there.
        case text(String)
    }

    /// What the shell read.
    public var read: Parts
    /// The field of the key, when the shell tells it apart from the one that took the focus.
    public var field: FieldInfo?
    /// Secure input is on for this field's app (a password field or prompt): nothing is composed, keys go straight in.
    public var secure: Bool
    /// Where the selection is (UTF-16), as the field reports it; nil: it tells none.
    public var selectedRange: Range<Int>?
    /// The selected text, and where (`Composer.Selection`); nil: none.
    public var selection: Composer.Selection?
    public var beforeCaret: BeforeCaret
    /// The text around the caret, without the draft (`@reply`'s context). Empty: the field was read and has nothing
    /// around the caret; nil: its text can't be read (where autocomplete goes by what was typed into it).
    public var text: FieldText?
    /// Asked whether the field is a password field (`Parts.passwordField`), the shell couldn't tell (the Mac: no
    /// Accessibility, nothing focused, no answer in time, the read failed): unknown, never none.
    public var passwordFieldUnknown: Bool
    /// Asked for the selection (`Parts.selection`), the field didn't tell one, and the shell reads it after the key
    /// instead (the Mac: with Accessibility, which may take a while): the draft waits for it (`Composer.selectionPending`).
    public var selectionFollows: Bool
    /// Asked whether the field is a password field (`Parts.passwordField`), the shell tells it after the key instead (the
    /// Mac: Accessibility, which may wait on a slow app, is asked off the key's thread): not told yet until it does
    /// (`SessionOutput.readPasswordField`, `SessionEvent.passwordField`), no rows meanwhile.
    public var passwordFieldFollows = false

    public init(read: Parts = [], field: FieldInfo? = nil, secure: Bool = false,
                selectedRange: Range<Int>? = nil, selection: Composer.Selection? = nil, beforeCaret: BeforeCaret = .unknown,
                text: FieldText? = nil, passwordFieldUnknown: Bool = false) {
        self.read = read
        self.field = field
        self.secure = secure
        self.selectedRange = selectedRange
        self.selection = selection
        self.beforeCaret = beforeCaret
        self.text = text
        self.passwordFieldUnknown = passwordFieldUnknown
        selectionFollows = false
    }
}
