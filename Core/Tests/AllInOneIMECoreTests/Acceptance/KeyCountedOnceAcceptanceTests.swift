import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/*
 0.7.7, "a key counted once" (owner, 2026-12-02), written from the spec by the tests' author, not from the
 implementation:

 1. With suggestions rows showing the key tap answers a key down first; left to the app (handled false), the app hands
    the same physical key to the input method again. That second delivery is dropped (answered as the first, nothing
    else sees it) even when the two events differ in their time, their characters, or their flags' other bits (Caps
    Lock, the numeric pad, fn, 0x100, a side), as long as the key and ⇧ ⌃ ⌥ ⌘ are the same and it comes within
    `KeyEchoes.window`. A different key or different ⇧ ⌃ ⌥ ⌘ is never a copy; two quick presses ("--", "ll") are two
    keys; a held key's repeats are keys; a key the tap took is never awaited; a key the tap never saw awaits no copy.
    "CR" then "-", "3", "2", "6", "2" gives the token "CR-3262", and the row picked replaces 7 characters.
 2. A row never silently puts in 0 characters or uses a negative token start: where the token isn't what is before the
    caret nothing wrong goes in, and the log says why, without anything typed.

 `KeyEchoes` is driven as the Mac's shell drives it (`InputController+KeyCopies.swift`): a key at the tap is asked with
 `atTap: true`, then answered; the app's handing over is asked without; nil means new, to be handled and told.
 */

// MARK: - How the app's event of a key differs from the tap's

/// What the app's event of a key has that the tap's didn't (it is otherwise the same key, with the same ⇧ ⌃ ⌥ ⌘).
enum KeyCopyDifference: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// The bit a keyboard's key down carries and the tap's event lost (the owner's "CR-" in Slack).
    case bit0x100
    /// A time of its own: later, earlier, none told.
    case laterTime, earlierTime, noTime
    /// What it types: unknown, or other.
    case noCharacters, otherCharacters
    case capsLock, numericPad, function
    /// A side's bit (the device-dependent ones), without the kind's.
    case sideBit
    /// All of them at once.
    case everything

    var testDescription: String { rawValue }

    func apply(to key: KeyEchoes.Key) -> KeyEchoes.Key {
        var copy = key
        switch self {
        case .bit0x100: copy.modifiers |= 0x100
        case .laterTime: copy.timestamp += 0.004
        case .earlierTime: copy.timestamp -= 0.003
        case .noTime: copy.timestamp = 0
        case .noCharacters: copy.characters = ""
        case .otherCharacters: copy.characters = copy.characters == "x" ? "y" : "x"
        case .capsLock: copy.modifiers |= 0x1_0000
        case .numericPad: copy.modifiers |= 0x20_0000
        case .function: copy.modifiers |= 0x80_0000
        case .sideBit: copy.modifiers |= 0x2000
        case .everything:
            copy.modifiers |= 0x100 | 0x1_0000 | 0x20_0000 | 0x80_0000 | 0x2000
            copy.timestamp += 0.007
            copy.characters = ""
        }
        return copy
    }
}

/// ⇧ ⌃ ⌥ ⌘ as the Mac's `NSEvent.ModifierFlags` has them (what `KeyEchoes.Key.modifiers` takes).
enum MacFlags {
    static let shift: UInt = 0x2_0000, control: UInt = 0x4_0000, option: UInt = 0x8_0000, command: UInt = 0x10_0000

    static func of(_ modifiers: KeyModifiers) -> UInt {
        var raw: UInt = 0
        if modifiers.contains(.shift) { raw |= shift }
        if modifiers.contains(.control) { raw |= control }
        if modifiers.contains(.option) { raw |= option }
        if modifiers.contains(.command) { raw |= command }
        return raw
    }
}

// MARK: - KeyEchoes, as the shell asks it

/// Spec 1 on `KeyEchoes` alone: which keys handed over by the app are the tap's key again, and which are keys.
@Suite struct KeyCountedOnceAcceptanceTests {
    /// The shell's side: every key asked, then answered if new; which keys reached the session (were new).
    struct Shell {
        var echoes = KeyEchoes()
        private(set) var keysHandled: [KeyEchoes.Key] = []

        /// The key tap asks about `key` (rows show) at `now`: answered `handled` if new. What the key was answered.
        mutating func atTap(_ key: KeyEchoes.Key, now: TimeInterval, handled: Bool) -> Bool {
            if let first = echoes.copy(of: key, now: now, atTap: true) { return first }
            keysHandled.append(key)
            echoes.answered(key, now: now, handled: handled, atTap: true)
            return handled
        }

        /// The app hands `key` over at `now`: answered `handled` if new. Whether it was new, and what it was answered.
        @discardableResult
        mutating func handedOver(_ key: KeyEchoes.Key, now: TimeInterval, handled: Bool = false) -> (new: Bool, handled: Bool) {
            if let first = echoes.copy(of: key, now: now) { return (false, first) }
            keysHandled.append(key)
            echoes.answered(key, now: now, handled: handled)
            return (true, handled)
        }
    }

    static let start: TimeInterval = 5_000

    static func key(_ code: UInt16, _ characters: String, _ modifiers: UInt = 0, at time: TimeInterval,
                    isRepeat: Bool = false) -> KeyEchoes.Key {
        KeyEchoes.Key(keyCode: code, characters: characters, modifiers: modifiers, isRepeat: isRepeat, timestamp: time)
    }

    /// "-" (0x1B), "l" (0x25), "C" (0x08 with ⇧), ↓ (0x7D), Tab (0x30), ⌘V (0x09 with ⌘).
    static let minus: (UInt16, String) = (0x1B, "-"), letterL: (UInt16, String) = (0x25, "l")

    /// The tap's key left to the app, then the app's event of it, however else it differs: dropped, answered as the tap
    /// answered it (the app's), and the session had the key once. With ⇧ (the tap's "C") too.
    @Test(arguments: KeyCopyDifference.allCases)
    func aKeyLeftToTheAppIsDroppedWhenTheAppHandsItOver(_ difference: KeyCopyDifference) {
        for (code, characters, modifiers) in [(UInt16(0x1B), "-", UInt(0)), (0x08, "C", MacFlags.shift | 0x2),
                                              (0x14, "3", 0)] {
            var shell = Shell()
            let tap = Self.key(code, characters, modifiers, at: Self.start - 0.002)
            let atTap = shell.atTap(tap, now: Self.start, handled: false)
            #expect(atTap == false)
            let app = difference.apply(to: tap)
            let answer = shell.handedOver(app, now: Self.start + 0.006, handled: true)
            #expect(!answer.new, "\(characters), \(difference): the app's event of the tap's key is a copy")
            #expect(answer.handled == false, "\(characters), \(difference): answered as the tap answered it (the app's)")
            #expect(shell.keysHandled == [tap], "\(characters), \(difference): the session had it once: \(shell.keysHandled)")
        }
    }

    /// The app may hand it over late, anywhere within `KeyEchoes.window`: still the tap's key. Past it, a key of its own.
    @Test func withinTheWindowACopyPastItAKey() {
        let late = KeyEchoes.window * 0.9
        var shell = Shell()
        let tap = Self.key(0x1B, "-", at: Self.start - 0.002)
        _ = shell.atTap(tap, now: Self.start, handled: false)
        let lateOne = shell.handedOver(KeyCopyDifference.bit0x100.apply(to: tap), now: Self.start + late)
        #expect(!lateOne.new, "\(late) s later: a copy")

        var after = Shell()
        _ = after.atTap(tap, now: Self.start, handled: false)
        var app = KeyCopyDifference.bit0x100.apply(to: tap)
        app.timestamp = Self.start + KeyEchoes.window + 0.5
        let past = after.handedOver(app, now: Self.start + KeyEchoes.window + 0.5)
        #expect(past.new, "past the window: a key of its own")
    }

    /// A different key handed over after the tap's: never its copy.
    @Test func aDifferentKeyIsNeverACopy() {
        for (code, characters) in [(UInt16(0x18), "="), (0x25, "l"), (0x1D, "0")] {
            var shell = Shell()
            let tap = Self.key(0x1B, "-", at: Self.start - 0.002)
            _ = shell.atTap(tap, now: Self.start, handled: false)
            let other = Self.key(code, characters, 0x100, at: Self.start - 0.002)
            let answer = shell.handedOver(other, now: Self.start + 0.004)
            #expect(answer.new, "\(characters) after the tap's \"-\": a key")
        }
    }

    /// The same key with ⇧, ⌃, ⌥ or ⌘ held on one and not on the other (either way round): never a copy.
    @Test(arguments: [MacFlags.shift, MacFlags.control, MacFlags.option, MacFlags.command])
    func differentShiftControlOptionOrCommandIsNeverACopy(_ flag: UInt) {
        for (tapFlags, appFlags) in [(UInt(0), flag), (flag, 0), (MacFlags.shift, MacFlags.shift | flag)] where tapFlags != appFlags {
            var shell = Shell()
            let tap = Self.key(0x1B, "-", tapFlags, at: Self.start - 0.002)
            _ = shell.atTap(tap, now: Self.start, handled: false)
            let app = Self.key(0x1B, "-", appFlags | 0x100, at: Self.start - 0.002)
            let answer = shell.handedOver(app, now: Self.start + 0.004)
            #expect(answer.new,
                    "flags 0x\(String(tapFlags, radix: 16)) at the tap, 0x\(String(appFlags, radix: 16)) handed over: a key of its own")
        }
    }

    /// Two quick presses of one key ("--", "ll"), each at the tap and each handed over by the app, in turn or the app
    /// behind: two keys, each copy dropped.
    @Test func twoQuickPressesOfOneKeyAreTwoKeys() {
        for (code, characters) in [Self.minus, Self.letterL] {
            for appBehind in [false, true] {
                var shell = Shell()
                let first = Self.key(code, characters, at: Self.start - 0.001)
                let second = Self.key(code, characters, at: Self.start + 0.039)
                let copies = [first, second].map { KeyCopyDifference.bit0x100.apply(to: $0) }
                var newOnes: [Bool] = []
                if appBehind {
                    _ = shell.atTap(first, now: Self.start, handled: false)
                    _ = shell.atTap(second, now: Self.start + 0.040, handled: false)
                    newOnes.append(shell.handedOver(copies[0], now: Self.start + 0.050).new)
                    newOnes.append(shell.handedOver(copies[1], now: Self.start + 0.052).new)
                } else {
                    _ = shell.atTap(first, now: Self.start, handled: false)
                    newOnes.append(shell.handedOver(copies[0], now: Self.start + 0.004).new)
                    _ = shell.atTap(second, now: Self.start + 0.040, handled: false)
                    newOnes.append(shell.handedOver(copies[1], now: Self.start + 0.044).new)
                }
                #expect(newOnes == [false, false], "\(characters)\(characters), app behind \(appBehind): copies \(newOnes)")
                #expect(shell.keysHandled == [first, second], "\(characters)\(characters), app behind \(appBehind): two keys")
            }
        }

        // Without rows (no tap), two quick presses handed over: two keys.
        var shell = Shell()
        for (index, time) in [Self.start - 0.001, Self.start + 0.035].enumerated() {
            let press = Self.key(0x1B, "-", 0x100, at: time)
            let answer = shell.handedOver(press, now: time + 0.003)
            #expect(answer.new, "press \(index + 1) of \"--\" with no rows: a key")
        }
        #expect(shell.keysHandled.count == 2)
    }

    /// A held key's repeats are keys: with rows showing (each at the tap, then handed over: each counted once) and
    /// without (handed over only: each a key).
    @Test func aHeldKeysRepeatsAreKeys() {
        var tapped = Shell()
        for index in 0..<5 {
            let time = Self.start + Double(index) * 0.033
            let press = Self.key(0x1B, "-", at: time, isRepeat: index > 0)
            _ = tapped.atTap(press, now: time + 0.001, handled: false)
            let answer = tapped.handedOver(KeyCopyDifference.bit0x100.apply(to: press), now: time + 0.004)
            #expect(!answer.new, "the app's event of press \(index): a copy")
        }
        #expect(tapped.keysHandled.count == 5, "the press and its 4 repeats, once each: \(tapped.keysHandled.count)")

        var untapped = Shell()
        for index in 0..<5 {
            let time = Self.start + Double(index) * 0.033
            let press = Self.key(0x1B, "-", 0x100, at: time, isRepeat: index > 0)
            let answer = untapped.handedOver(press, now: time + 0.003)
            #expect(answer.new, "press \(index) with no rows: a key")
        }
        #expect(untapped.keysHandled.count == 5)
    }

    /// A key the tap took (handled: a row put in with Tab, ↓ moved) no app has: the next press of it, handed over by the
    /// app (the rows gone), is a key, answered anew.
    @Test func aKeyTheTapTookIsNeverExpectedBack() {
        for (code, characters) in [(UInt16(0x30), "\t"), (0x7D, "\u{F701}"), (0x1B, "-")] {
            var shell = Shell()
            let taken = Self.key(code, characters, at: Self.start - 0.001)
            let atTap = shell.atTap(taken, now: Self.start, handled: true)
            #expect(atTap)
            let next = Self.key(code, characters, 0x100, at: Self.start + 0.150)
            let answer = shell.handedOver(next, now: Self.start + 0.152, handled: false)
            #expect(answer.new && answer.handled == false, "\(characters.debugDescription) pressed again: a key, the app's")
            #expect(shell.keysHandled == [taken, next])
        }
    }

    /// A key the tap never saw (no rows showing) awaits no copy: the app's event is a key, and the next press like it
    /// too, whatever its bits.
    @Test func aKeyTheTapNeverSawAwaitsNoCopy() {
        var shell = Shell()
        let first = Self.key(0x1B, "-", 0x100, at: Self.start - 0.001)
        let firstAnswer = shell.handedOver(first, now: Self.start)
        #expect(firstAnswer.new)
        let second = Self.key(0x1B, "-", 0, at: Self.start + 0.120)
        let secondAnswer = shell.handedOver(second, now: Self.start + 0.122)
        #expect(secondAnswer.new, "a second press, its bits other: a key")
        #expect(shell.keysHandled == [first, second])
    }
}

// MARK: - The session, with rows showing

/// Spec 1 and 2 through a text field's `InputSession`, its keys as the Mac's shell has them: while rows show, each key
/// at the key tap first, then handed over by the app (its own event: `difference`), each asked of one `KeyEchoes`;
/// what the session answers false the app types. The rig: SuggestionsAcceptanceTests.swift.
@Suite(.serialized, SuggestionsOneAtATime())
struct KeyCountedOnceSessionAcceptanceTests {
    func inEnglish(_ body: () throws -> Void) async rethrows { try await withInterfaceLanguage("en", body) }

    /// A field whose keys reach the session as the Mac's do.
    final class TappedField {
        let field: SuggestionsField
        let difference: KeyCopyDifference
        private var echoes = KeyEchoes()
        private var clock: TimeInterval = 3_000
        /// How many times the session was handed a key.
        private(set) var keysToSession = 0

        init(_ field: SuggestionsField, difference: KeyCopyDifference = .bit0x100) {
            self.field = field
            self.difference = difference
        }

        /// The user presses `key`, `apart` seconds after the last: at the tap first while rows show; then, unless the
        /// session took it there, the app hands it over and types it unless taken. Whether the session took it.
        @discardableResult
        func press(_ key: KeyEvent, apart: TimeInterval = 0.15) -> Bool {
            clock += apart
            let tapKey = KeyEchoes.Key(keyCode: key.keyCode, characters: key.characters, modifiers: MacFlags.of(key.modifiers),
                                       isRepeat: key.isRepeat, timestamp: clock)
            if !field.rows.isEmpty, answer(key, as: tapKey, now: clock + 0.001, atTap: true) {
                field.noteTimers()
                return true
            }
            let handled = answer(key, as: difference.apply(to: tapKey), now: clock + 0.005, atTap: false)
            if !handled, let text = key.printableText { field.host.document += text }
            field.noteTimers()
            return handled
        }

        func type(_ text: String, apart: TimeInterval = 0.15) {
            for character in text { press(SuggestionKeys.key(character), apart: apart) }
        }

        private func answer(_ key: KeyEvent, as echo: KeyEchoes.Key, now: TimeInterval, atTap: Bool) -> Bool {
            if let first = echoes.copy(of: echo, now: now, atTap: atTap) { return first }
            keysToSession += 1
            let handled = field.host.press(key)
            echoes.answered(echo, now: now, handled: handled, atTap: atTap)
            return handled
        }
    }

    static func review(_ number: Int, _ title: String) -> CompletionItem {
        let match = "CR-\(number)", url = "https://reviews.example.com/\(match)"
        return CompletionItem(match: match, title: title, arg: match, variables: ["title": title, "url": url])
    }

    static let reviews = [review(3261, "Fix the login form"), review(3262, "Faster startup"), review(3270, "Docs"),
                          review(3311, "Dark mode")]

    /// The link a row puts in, in place of the token.
    static func link(_ item: CompletionItem) -> String { "[\(item.title ?? "")](\(item.variables?["url"] ?? ""))" }

    /// Code reviews after "CR" (from the prefix on), a Markdown link in place of the token.
    static let manifest = """
        { "name": "reviews", "version": "1.0.0", "type": "script", "script": "main.js", "hosts": ["reviews.example.com"],
          "completions": [
            { "name": "reviews", "title": "Code reviews", "prefix": "CR", "minChars": 0, "compare": "prefix", "list": true,
              "insert": { "default": "[{title}]({url})" } } ] }
        """

    static func world() throws -> SuggestionsWorld {
        let world = SuggestionsWorld()
        let plugin = try #require(try SuggestionsPlugins.install(manifest, in: world.folder))
        world.plugins.append(plugin)
        world.runtime.list("reviews", items: reviews)
        world.enable(plugin, "reviews")
        return world
    }

    /// The field's changes made by the session since output `start`.
    static func replacements(_ field: SuggestionsField, since start: Int) -> [(text: String, range: Range<Int>?)] {
        field.host.outputs.dropFirst(start).compactMap { output in
            if case let .replace(text, range) = output { (text, range) } else { nil }
        }
    }

    /// "CR" typed, then "-", "3", "2", "6", "2" with the rows showing, each key handed over again by the app with its
    /// own event (`difference`): the field and the token are "CR-3262", the session had each key once, and the row
    /// picked (Tab) replaces the 7 characters with its link.
    @Test(arguments: KeyCopyDifference.allCases)
    func typingCR3262WithRowsShowingCountsEachKeyOnce(_ difference: KeyCopyDifference) async throws {
        try await inEnglish {
            let world = try Self.world()
            let tapped = TappedField(world.field(), difference: difference)
            let field = tapped.field
            tapped.type("CR")
            #expect(field.settle { !field.rows.isEmpty }, "rows for \"CR\": \(field.rows.map(\.text))")
            for character in "-3262" {
                tapped.press(SuggestionKeys.key(character))
                #expect(field.settle { !field.rows.isEmpty }, "rows after \(character): \(field.rows.map(\.text))")
            }
            #expect(field.document == "CR-3262", "\(difference): \(field.document)")
            #expect(field.host.session.suggesting.token == "CR-3262", "\(difference): \(field.host.session.suggesting.token)")
            #expect(tapped.keysToSession == 7, "\(difference): each key once: \(tapped.keysToSession)")
            #expect(field.settle { field.rows.map(\.text).contains { $0.contains("CR-3262") } }, "\(field.rows.map(\.text))")

            let before = field.host.outputs.count
            #expect(tapped.press(SuggestionKeys.tab), "Tab picks the row (at the tap)")
            let replaced = Self.replacements(field, since: before)
            #expect(replaced.count == 1 && replaced.first?.range?.count == 7,
                    "\(difference): one replacement of 7 characters: \(replaced.map { "\($0.text) \(String(describing: $0.range))" })")
            #expect(replaced.first?.range?.lowerBound == 0, "\(difference): \(String(describing: replaced.first?.range))")
            #expect(field.document == Self.link(Self.reviews[1]), "\(difference): \(field.document)")
        }
    }

    /// The same in Slack, where the owner saw "CR-" counted "CR--".
    @Test func inSlackToo() async throws {
        try await inEnglish {
            let world = try Self.world()
            let tapped = TappedField(world.field(app: SuggestionsApps.slack))
            let field = tapped.field
            tapped.type("CR")
            #expect(field.settle { !field.rows.isEmpty }, "rows for \"CR\": \(field.rows.map(\.text))")
            for character in "-3262" {
                tapped.press(SuggestionKeys.key(character))
                _ = field.settle { !field.rows.isEmpty }
            }
            #expect(field.document == "CR-3262" && field.host.session.suggesting.token == "CR-3262",
                    "\(field.document), \(field.host.session.suggesting.token)")
            let before = field.host.outputs.count
            #expect(tapped.press(SuggestionKeys.tab))
            #expect(Self.replacements(field, since: before).map { $0.range?.count } == [7], "\(field.host.outputs.dropFirst(before))")
            #expect(field.document == Self.link(Self.reviews[1]), "\(field.document)")
        }
    }

    /// Two quick presses of one key while rows show ("33", "11" of "CR-3311", 40 ms apart): two keys, each once.
    @Test func twoQuickPressesWhileRowsShowAreTwoKeys() async throws {
        try await inEnglish {
            let world = try Self.world()
            let tapped = TappedField(world.field())
            let field = tapped.field
            tapped.type("CR")
            #expect(field.settle { !field.rows.isEmpty })
            tapped.type("-3311", apart: 0.04)
            _ = field.settle { !field.rows.isEmpty }
            #expect(field.document == "CR-3311" && field.host.session.suggesting.token == "CR-3311",
                    "\(field.document), \(field.host.session.suggesting.token)")
            #expect(tapped.keysToSession == 7, "\(tapped.keysToSession)")
            let before = field.host.outputs.count
            #expect(tapped.press(SuggestionKeys.tab))
            #expect(Self.replacements(field, since: before).map { $0.range?.count } == [7], "\(field.host.outputs.dropFirst(before))")
            #expect(field.document == Self.link(Self.reviews[3]), "\(field.document)")
        }
    }

    // MARK: - Spec 2: a row that can't go in

    /// The lines logged while `body` runs.
    static func logged(_ body: () -> Void) -> [String] {
        let heard = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { line in heard.withLock { $0.append(line) } }
        body()
        stop()
        return heard.withLock { $0 }
    }

    /// What may never be in the log: anything typed or listed.
    static let typed = ["CR-", "3262", "326", "Faster startup", "reviews.example.com"]

    /// The session's token "CR-3262" is longer than the text before the caret ("R-3262": a key the session had and the
    /// field didn't): the row picked replaces nothing before the field's text (no negative start), nothing wrong goes in,
    /// and the log says why, without the token.
    @Test func aTokenLongerThanTheTextBeforeTheCaretPutsNothingWrongIn() async throws {
        try await inEnglish {
            let world = try Self.world()
            let field = world.field()
            field.type("CR")
            #expect(field.settle { !field.rows.isEmpty })
            for character in "-3262" {
                field.press(SuggestionKeys.key(character))
                _ = field.settle { !field.rows.isEmpty }
            }
            #expect(field.host.session.suggesting.token == "CR-3262", "\(field.host.session.suggesting.token)")
            #expect(field.rows.map(\.text).contains { $0.contains("CR-3262") }, "\(field.rows.map(\.text))")
            field.host.document = "R-3262"

            let before = field.host.outputs.count
            let lines = Self.logged { _ = field.press(SuggestionKeys.tab) }
            let replaced = Self.replacements(field, since: before)
            #expect(!replaced.contains { ($0.range?.lowerBound ?? 0) < 0 }, "a negative start: \(replaced.map { String(describing: $0.range) })")
            #expect(replaced.isEmpty, "the token isn't before the caret: nothing replaced: \(replaced.map(\.text))")
            #expect(field.document == "R-3262", "nothing wrong put in: \(field.document)")
            Self.expectSaysWhy(lines)
        }
    }

    /// The token "CR-326" while the field has "CR-3262" before the caret (a key the field had and the session didn't):
    /// the row picked doesn't take out the wrong characters (no "C" left before a link), and the log says why.
    @Test func aTokenThatIsNotBeforeTheCaretPutsNothingWrongIn() async throws {
        try await inEnglish {
            let world = try Self.world()
            let field = world.field()
            field.type("CR")
            #expect(field.settle { !field.rows.isEmpty })
            for character in "-326" {
                field.press(SuggestionKeys.key(character))
                _ = field.settle { !field.rows.isEmpty }
            }
            #expect(field.settle { field.rows.map(\.text).contains { $0.contains("CR-3261") } }, "\(field.rows.map(\.text))")
            field.host.document += "2"

            let lines = Self.logged { _ = field.press(SuggestionKeys.tab) }
            let link = Self.link(Self.reviews[0])
            #expect(field.document == "CR-3262" || field.document == link, "nothing wrong put in: \(field.document)")
            if field.document == "CR-3262" { Self.expectSaysWhy(lines) }
        }
    }

    /// The log says why a row put nothing in (never "0 characters" alone), and nothing typed or listed is in it.
    static func expectSaysWhy(_ lines: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        let suggestions = lines.filter { $0.localizedCaseInsensitiveContains("suggestions") }
        #expect(suggestions.contains { $0.localizedCaseInsensitiveContains("token") || $0.localizedCaseInsensitiveContains("caret") },
                "the log says why: \(suggestions)", sourceLocation: sourceLocation)
        #expect(!lines.contains { $0.contains("(0 characters)") }, "silently 0 characters: \(lines)", sourceLocation: sourceLocation)
        for text in typed {
            #expect(!lines.contains { $0.contains(text) }, "\"\(text)\" logged: \(lines.filter { $0.contains(text) })",
                    sourceLocation: sourceLocation)
        }
    }
}
