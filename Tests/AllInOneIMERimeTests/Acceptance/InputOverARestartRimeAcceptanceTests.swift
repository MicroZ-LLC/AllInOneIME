import AllInOneIMETestSupport
@testable import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing

enum LibrimeRestart: String, CaseIterable, Sendable {
    case deployedAgain, learnedWordsSynced

    func happen(meanwhile: @escaping () -> Void = {}) throws {
        let service = RimeService.shared, before = service.generation
        defer { service.beforeMaintenance = nil }
        switch self {
        case .deployedAgain:
            service.beforeMaintenance = meanwhile
            service.redeploy()
        case .learnedWordsSynced:
            try #require(service.syncUserData())
        }
        try #require(service.waitUntilReady(timeout: 120) && service.generation > before, "librime started anew")
    }
}

enum BeforeTheNextKey: String, CaseIterable, Sendable {
    case click, commit, cancel, anotherAppAndBack

    func happen(in field: FieldWithLibrime) {
        switch self {
        case .click: field.host.send(.pointerDown)
        case .commit: field.host.send(.commit)
        case .cancel: field.host.send(.cancel)
        case .anotherAppAndBack:
            field.host.send(.blur)
            field.enter()
        }
    }
}

final class FieldWithLibrime: @unchecked Sendable {
    static let languages: [Language] = [.english, .chinese, .french, .korean, .hindi]
    static let chosen: [(start: Language, chosen: Language)] = [
        (.english, .english), (.chinese, .english), (.english, .chinese), (.chinese, .chinese),
        (.french, .french), (.chinese, .french), (.english, .korean), (.chinese, .hindi),
    ]

    let name: String
    let language: Language
    var scheme: PinyinScheme { didSet { config.pinyinScheme = scheme.setting } }
    var config = Config.default
    private(set) var host: FakeHost!
    private var now: TimeInterval = 100

    init(start: Language, chosen: Language, scheme: PinyinScheme = .full) throws {
        name = "\(chosen) in a field that starts in \(start)"
        (language, self.scheme) = (chosen, scheme)
        config.uiLanguage = "en"
        config.pinyinScheme = scheme.setting
        config.inputLanguages = Self.languages
        config.defaultInput = start
        config.autocomplete = false
        var services = SessionServices(loadSettings: { [unowned self] in config })
        services.usableLanguages = { $0 }
        services.hangulTables = { PackData.hangul }
        services.hindiTables = { PackData.hindi }
        services.pointerUsedWithin = { _ in false }
        services.uptime = { [unowned self] in now }
        services.englishDictionary = { RimeService.shared.englishDictionary }
        services.levelOne = {
            if let session = RimeService.shared.makeSession() { return .engine(session) }
            return RimeService.shared.isStarted ? .starting : .none
        }
        services.engineIsValid = { ($0 as? RimeSession)?.isValid ?? true }
        host = FakeHost(services: services)
        host.app = "com.example.chat"
        host.appTypesKeys = true
        enter()
        for _ in Self.languages where host.composer.input != .language(chosen) { tapShift() }
        try #require(host.composer.input == .language(chosen) && typed(chosen) == sample(chosen).text,
                     "\(name), before the restart: \(host.document)")
    }

    func enter() {
        host.focus()
        let asked = host.outputs.compactMap { if case let .readPasswordField(focus) = $0 { focus } else { nil } }
        if let focus = asked.last { host.send(.passwordField(false, focus: focus)) }
    }

    private func tapShift() {
        host.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [.shift, .leftShift], timestamp: now))
        now += 0.1
        host.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [], timestamp: now))
        now += 0.5
    }

    private static let codes: [Character: UInt16] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07, "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D,
        "e": 0x0E, "r": 0x0F, "y": 0x10, "t": 0x11, "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23, "l": 0x25, "j": 0x26, "k": 0x28, "n": 0x2D, "m": 0x2E,
    ]

    private func type(_ keys: String) {
        for character in keys {
            host.press(character == " " ? space : character == "@" ? FakeHost.at : key(character, code: Self.codes[character] ?? 0))
        }
    }

    func openDraft(_ draft: String) throws {
        host.document = ""
        type(draft)
        try #require(host.composer.draft == draft, "\(name), the draft: \(host.composer.draft)")
    }

    private func sample(_ language: Language) -> (keys: String, text: String) {
        switch language {
        case .chinese: (scheme == .wubi ? "wqvb " : "nihao ", "你好")
        case .english, .french: ("nihao ", "nihao ")
        case .korean: ("gksrmf ", "한글 ")
        case .hindi: ("namaste ", "नमस्ते ")
        }
    }

    func typed(_ language: Language) -> String {
        host.document = ""
        type(sample(language).keys)
        return host.document
    }

    func expect(_ language: Language, _ when: String, toldAtOnce: Bool = true, at location: SourceLocation = #_sourceLocation) {
        let told = host.composer.input
        #expect(!toldAtOnce || told == .language(language), "\(name), told \(when)", sourceLocation: location)
        let text = typed(language)
        #expect(text == sample(language).text, "\(name), typed \(when)", sourceLocation: location)
        #expect(host.composer.input == .language(language), "\(name), told once a word was typed \(when)", sourceLocation: location)
    }
}

extension RimeEngineTests {
    @Suite(.enabled(if: RimeWorker.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct InputOverARestartRimeAcceptanceTests {
        init() throws {
            _ = try RimeFixture.startup.get()
            try #require(RimeService.shared.waitUntilReady(timeout: 120))
            try #require(RimeService.shared.englishDictionary(waitingUpTo: 30) != nil)
        }

        private static func fields(draft: String? = nil) throws -> [(field: FieldWithLibrime, event: BeforeTheNextKey)] {
            var fields: [(field: FieldWithLibrime, event: BeforeTheNextKey)] = []
            for event in BeforeTheNextKey.allCases {
                for (start, chosen) in FieldWithLibrime.chosen {
                    let field = try FieldWithLibrime(start: start, chosen: chosen)
                    if let draft { try field.openDraft(draft) }
                    fields.append((field, event))
                }
            }
            return fields
        }

        private static func fieldsAndAnotherLanguage() throws -> [(field: FieldWithLibrime, other: Language)] {
            var fields: [(field: FieldWithLibrime, other: Language)] = []
            for (start, chosen) in FieldWithLibrime.chosen {
                for other in FieldWithLibrime.languages where other != start {
                    fields.append((try FieldWithLibrime(start: start, chosen: chosen), other))
                }
            }
            return fields
        }

        @Test(arguments: LibrimeRestart.allCases)
        func theLanguageStaysWhenSomethingOtherThanAKeyComesFirst(_ restart: LibrimeRestart) throws {
            let fields = try Self.fields()
            try restart.happen()
            for (field, event) in fields {
                event.happen(in: field)
                field.expect(field.language, "after \(event)")
            }
        }

        @Test func theLanguageStaysWhenItComesWhileLibrimeStarts() throws {
            let fields = try Self.fields()
            try LibrimeRestart.deployedAgain.happen {
                for (field, event) in fields { event.happen(in: field) }
            }
            for (field, event) in fields { field.expect(field.language, "after \(event) while librime started", toldAtOnce: false) }
        }

        @Test func theLanguageStaysWhenItEndsADraft() throws {
            let fields = try Self.fields(draft: "@translate ")
            try LibrimeRestart.deployedAgain.happen()
            for (field, event) in fields {
                event.happen(in: field)
                if field.host.composer.isComposing { field.host.press(FakeHost.escape) }
                field.expect(field.language, "after \(event) with a draft open")
            }
        }

        @Test(arguments: [false, true])
        func aLanguageSetBeforeTheNextKeyCounts(asMode: Bool) throws {
            let fields = try Self.fieldsAndAnotherLanguage()
            try LibrimeRestart.deployedAgain.happen()
            for (field, set) in fields {
                if asMode { field.host.composer.setInputMode(set) } else { field.host.composer.setInput(.language(set)) }
                field.expect(set, "after \(set) was set")
            }
        }

        @Test func aNewStartLanguageCountsBeforeTheNextKey() throws {
            let fields = try Self.fieldsAndAnotherLanguage()
            try LibrimeRestart.deployedAgain.happen()
            for (field, new) in fields {
                field.config.defaultInput = new
                field.host.send(.configChanged)
                field.expect(new, "after \(new) became the start language")
            }
        }

        @Test func aSessionFromBeforeStillTellsWhetherItTypedLetters() throws {
            let letters = try RimeFixture.session(), pinyin = try RimeFixture.session()
            letters.setAsciiMode(true)
            #expect(letters.snapshot().isAsciiMode && !pinyin.snapshot().isAsciiMode)
            try LibrimeRestart.deployedAgain.happen()
            #expect(!letters.isValid && letters.snapshot().isAsciiMode && !letters.snapshot().isComposing)
            #expect(!pinyin.isValid && !pinyin.snapshot().isAsciiMode)
            letters.setAsciiMode(false)
            pinyin.setAsciiMode(true)
            #expect(!letters.snapshot().isAsciiMode && pinyin.snapshot().isAsciiMode, "what was set since counts")
            #expect(try !RimeFixture.session().snapshot().isAsciiMode, "a new session begins with pinyin")
        }
    }
}
