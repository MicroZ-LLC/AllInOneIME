import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The rig of the auto language acceptance tests (`AutoLanguageAcceptanceTests`, `AutoLanguageConversationsAcceptanceTests`):
// it plays the Mac shell, as those files' headers say. Moved out of the first file unchanged but for what the owner's
// decisions for 0.7.7 (2026-12-01, D4, D5, D8) made the shell tell: whether the window's title tells the conversation
// (`specific`), whether the field is in a toolbar (`toolbar`), and this install's salt.

/// Apps the fields are in: made-up ids, so that nothing an app is known for elsewhere plays in, but WeChat's (A8).
enum AutoLanguageApps {
    static let chat = "com.example.chat"
    static let messenger = "com.example.messenger"
    static let mail = "com.example.mail"
    static let terminal = "com.example.terminal"
    static let weChat = "com.tencent.xinWeChat"
}

/// Conversations' last messages as a shell reads them: one piece of text a line.
enum AutoLanguageMessages {
    static let chinese = "明天上午十点开会\n好的，我准备一下材料\n记得带上周的报告"
    static let english = "Can we move the review to Friday?\nSure, Friday works for me\nGreat, I'll update the invite"
}

/// A launch of the input method on the Mac: its settings, its clock, what it learned (shared by its fields), and the text
/// field that has the focus.
final class AutoLanguageRig {
    /// What the session reads of the system: the settings as Settings saved them, secure input, the time.
    final class World: @unchecked Sendable {
        var config: Config
        var secureInput = false
        var now: TimeInterval = 100
        init(_ config: Config) { self.config = config }
    }

    let world: World
    private let services: SessionServices
    private var current: FakeHost?

    /// An install's salt, as its shell keeps it (made up); another install has another.
    static let salt = Data(repeating: 0x5A, count: 32)

    /// What this launch learned on the device; handed to another rig, that one is a later launch on the same device.
    var learned: LearnedStore { services.learned }

    /// Chinese and English the input languages (`languages`), fields starting in `start`; `englishWords`: rime-ice's
    /// English dictionary (none: no English words among the Chinese input's candidates). D8: `salt` is what this
    /// install's conversations are kept with (nil: the shell couldn't keep or read it); `learned`: an earlier launch's.
    init(start: Language, languages: [Language] = [.chinese, .english], englishWords: [String]? = nil,
         salt: Data? = AutoLanguageRig.salt, learned: LearnedStore? = nil) {
        var config = Config.default
        config.uiLanguage = "en"
        config.inputLanguages = languages
        config.defaultInput = start
        let world = World(config)
        self.world = world
        var services = SessionServices(loadSettings: { world.config })
        services.secureInputActive = { world.secureInput }
        services.pointerUsedWithin = { _ in false }
        services.uptime = { world.now }
        let dictionary = englishWords.map { EnglishDictionary($0) }
        services.englishDictionary = { dictionary }
        // D8: the salt available in the test world, as on a Mac whose keychain keeps it; none: as where it refused.
        services.weekStats = WeekStats(salt: salt)
        if salt == nil { services.weekStats.countsApps = false }
        if let learned { services.learned = learned }
        self.services = services
    }

    /// The field before loses the focus, and an empty text field of `app` takes it, with an engine of its own; the shell
    /// then tells whether it is a password field (`passwordField`; nil: it can't tell, as in an app that tells nothing).
    @discardableResult
    func field(app: String = AutoLanguageApps.chat, terminal: Bool = false, passwordField: Bool? = false,
               engine: FakeEngine = FakeEngine()) -> FakeHost {
        current?.send(.blur)
        var services = services
        services.levelOne = { .engine(engine) }
        let host = FakeHost(services: services)
        host.app = app
        host.terminal = terminal
        host.appTypesKeys = true
        host.passwordField = passwordField ?? false
        host.cannotTellPasswordField = passwordField == nil
        host.focus()
        let asked = host.outputs.compactMap { if case let .readPasswordField(focus) = $0 { focus } else { nil } }
        if let focus = asked.last { host.send(.passwordField(passwordField, focus: focus)) }
        current = host
        return host
    }

    /// The shell answers the last read of the conversation the session asked `field` for, with what it read there (only
    /// the parts asked for): the window's title, the chat's name, the text before the caret, the last messages. False:
    /// no read was asked. D4: `specific` says the title is a web page's (a browser tab's, an Electron app's page), which
    /// tells the conversation; false: a native app's window title, which may be the same for all its chats. D5:
    /// `toolbar` says the field is in a toolbar (an address bar, a search field).
    @discardableResult
    func answer(_ field: FakeHost, title: String?, name: String? = nil, before: String? = "", messages: String? = nil,
                specific: Bool = false, toolbar: Bool = false) -> Bool {
        guard let asked = field.conversationReads.last else { return false }
        let parts = asked.parts
        let read = ConversationRead(title: parts.contains(.title) ? title : nil, name: parts.contains(.title) ? name : nil,
                                    before: parts.contains(.text) ? before : nil,
                                    messages: parts.contains(.messages) ? messages : nil,
                                    titleIsSpecific: specific, inToolbar: toolbar)
        field.send(.conversation(read, focus: asked.focus))
        return true
    }

    /// A tap of Shift on its own: the user's own switch of the input language.
    func shiftTap(_ field: FakeHost) {
        field.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [.shift, .leftShift], timestamp: world.now))
        world.now += 0.1
        field.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [], timestamp: world.now))
        world.now += 0.5
    }

    /// A click in `field`'s window (on another channel, or in the field), or a key the app takes: a moment later the
    /// session has had the time to ask for the conversation again. The count of reads asked for so far.
    @discardableResult
    func after(_ field: FakeHost, click: Bool = false, key: KeyEvent? = nil) -> Int {
        if click { field.send(.pointerDown) }
        if let key { field.press(key) }
        passTime(field)
        return field.conversationReads.count
    }

    /// Time passes until the timers `field` started are due, and they fire.
    func passTime(_ field: FakeHost) {
        world.now += (field.timers.compactMap { field.timerDelays[$0] }.max() ?? 0) + 0.1
        field.fireTimers()
    }
}
