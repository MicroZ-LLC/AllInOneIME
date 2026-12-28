import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct MagicKeyNamedAcceptanceTests {
    typealias Named = MagicKeyNamed

    static let examples = ["200*15%", "明天下午三点开会", "safari"]

    struct Stroke: Equatable {
        var keyCode: UInt16
        var held: Modifiers
        var characters: String
        static let escape = Stroke(keyCode: VirtualKey.escape, held: [], characters: "")
    }

    static func value(_ key: String) throws -> String {
        try #require(try Named.app.get()[key], "the child said nothing of \(key)")
    }

    static func strokes(_ key: String, cancel: Bool, _ index: Int) throws -> [Stroke] {
        try value("strokes.\(key).\(cancel).\(index)").split(separator: ";").map { told in
            let parts = told.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            try #require(parts.count == 3, "\(told)")
            let characters = try #require(Data(base64Encoded: parts[2]))
            return Stroke(keyCode: try #require(UInt16(parts[0])), held: Modifiers(rawValue: try #require(UInt16(parts[1]))),
                          characters: String(decoding: characters, as: UTF8.self))
        }
    }

    static func isFreeOfSymbols(_ text: String) -> Bool { !text.contains("@") && !text.contains("~") }

    @Test func everyInterfaceLanguageIsLookedAt() throws {
        let languages = try Named.languages()
        #expect(languages.count >= 8, "\(languages)")
        #expect(try Self.value("languages") == languages.joined(separator: ","))
    }

    @Test(arguments: [("commandSpace", 0x31, Modifiers.command), ("optionSpace", 0x31, .option), ("controlF5", 0x60, .control),
                      ("shiftF6", 0x61, .shift), ("controlShiftK", 0x28, [.control, .shift])] as [(String, UInt16, Modifiers)])
    func g1_aCombinationIsPressedOnceBeforeTheExample(name: String, keyCode: UInt16, modifiers: Modifiers) throws {
        for cancel in [false, true] {
            for (index, example) in ([""] + Self.examples).enumerated() {
                let strokes = try Self.strokes(name, cancel: cancel, index)
                let opening = (cancel ? [Stroke.escape, .escape] : []) + [Stroke(keyCode: keyCode, held: modifiers, characters: "")]
                #expect(Array(strokes.prefix(opening.count)) == opening, "\(name), \(example), cancel \(cancel): \(strokes)")
                let rest = Array(strokes.dropFirst(opening.count))
                #expect(rest.map(\.characters) == example.map(String.init), "\(name), \(example), cancel \(cancel): \(strokes)")
                #expect(rest == Array(try Self.strokes("none", cancel: false, index).dropFirst()), "\(name), \(example): other keys for the example")
                #expect(strokes.allSatisfy { Self.isFreeOfSymbols($0.characters) }, "\(name), \(example): types the stored character: \(strokes)")
            }
        }
    }

    @Test func g1_withoutACombinationTheStrokesAreWhatTheyWere() throws {
        for cancel in [false, true] {
            for (index, example) in ([""] + Self.examples).enumerated() {
                let strokes = try Self.strokes("none", cancel: cancel, index)
                #expect(strokes == (try Self.strokes("unsaid", cancel: cancel, index)))
                let opening = (cancel ? [Stroke.escape, .escape] : []) + [Stroke(keyCode: 0x13, held: .shift, characters: "@")]
                #expect(Array(strokes.prefix(opening.count)) == opening, "\(example), cancel \(cancel): \(strokes)")
                #expect(strokes.dropFirst(opening.count).map(\.characters) == example.map(String.init), "\(example): \(strokes)")
            }
        }
    }

    @Test func g1_theGuidePressesTheCombinationWithItsModifiers() throws {
        let functions = try FollowUpFront078Source.functions(in: "Sources/AllInOneIME/StartView.swift")
        let type = try #require(functions.first { $0.name == "type" }, "no type")
        #expect(type.body.range(of: #"StartModel\.strokes\([^\n]*\bchord:\s*chord\b"#, options: .regularExpression) != nil,
                "the guide's keys aren't told the combination: \(type.body)")
        let post = try #require(functions.first { $0.name == "post" }, "no post")
        #expect(post.body.range(of: #"\.flags\s*=[^\n]*\.held\b"#, options: .regularExpression) != nil,
                "the modifiers of a stroke aren't posted: \(post.body)")
    }

    @Test(arguments: Named.chords + Named.symbols)
    func g2_theFieldHoldsTheExampleAfterTheCharacterThatWorks(item: Named.Case) throws {
        #expect(try Self.value("\(item.name).examples") == Self.examples.joined(separator: "\n"))
        for (index, example) in ([""] + Self.examples).enumerated() {
            #expect(try Self.value("\(item.name).field.\(index)") == "|" + item.prefix + example, "\(item), \(example)")
        }
    }

    @Test func g2_theGuideNeverReadsTheStoredCharacterItself() throws {
        let code = try AuditCSource.code("Sources/AllInOneIME/StartView.swift")
        #expect(!code.contains("commandTrigger"), "StartView reads the stored character, which does nothing while a combination is set")
        #expect(code.contains("commandPrefix"))
    }

    static func title(_ item: Named.Case, _ language: String) throws -> String {
        try Named.text("%@ 后面，想说什么就打什么", "After %@, type what you want", in: language)
            .replacingOccurrences(of: "%@", with: item.key(language))
    }

    static func note(_ item: Named.Case, _ language: String) throws -> String {
        try Named.text("没有「辅助功能」权限，AllInOneIME 没法替你在这里打字：例子只会填进框里，不会列出能做的事。可以自己打 %@ 和想说的话，或者在 系统设置 → 隐私与安全性 → 辅助功能 里允许 AllInOneIME。",
                       "Without Accessibility, AllInOneIME can't type here for you: an example is only put in the field, and no list opens. Type %@ and your text yourself, or allow AllInOneIME in System Settings → Privacy & Security → Accessibility.",
                       in: language).replacingOccurrences(of: "%@", with: item.key(language))
    }

    static func checkGuide(_ item: Named.Case) throws {
        for language in try Named.languages() {
            for state in ["allowed", "notAllowed"] {
                let key = "\(item.name).\(language).guide.\(state)"
                let words = try value(key + ".words").components(separatedBy: "\n")
                #expect(words.contains(try title(item, language)), "\(key): \(words)")
                #expect(words.contains(try note(item, language)) == (state == "notAllowed"), "\(key): \(words)")
                let buttons = try value(key + ".buttons").components(separatedBy: "\n")
                #expect(Array(buttons.prefix(examples.count)) == examples.map { item.prefix + $0 }, "\(key): \(buttons)")
                if item.chord != nil { #expect(words.allSatisfy(isFreeOfSymbols), "\(key) shows the stored character: \(words)") }
            }
        }
    }

    @Test(arguments: Named.chords)
    func g3_theGuideNamesTheCombinationAndShowsTheExamplesAlone(item: Named.Case) throws { try Self.checkGuide(item) }

    @Test(arguments: Named.symbols)
    func g3_withoutACombinationTheGuideNamesTheCharacter(item: Named.Case) throws { try Self.checkGuide(item) }

    @Test func g3_commandSpaceIsShownAsItsSymbols() throws {
        let words = try Self.value("commandSpaceOverAt.en.guide.notAllowed.words")
        #expect(words.contains("After ⌘␣, type what you want"), "\(words)")
        #expect(words.contains("Type ⌘␣ and your text yourself"), "\(words)")
    }

    static func checkPanel(_ item: Named.Case) throws {
        let lines = [("用 @reminder 加的提醒会显示在这里", "Reminders added with @reminder show up here"),
                     ("用 @agent 交给 Claude Code 后台的任务会显示在这里", "Tasks @agent hands to Claude Code in the background show up here")]
        for language in try Named.languages() {
            let key = "\(item.name).\(language).panel"
            #expect(try value(key + ".state") == "true", "\(key): the empty lists aren't there")
            let words = try value(key + ".words").components(separatedBy: "\n")
            for (chinese, english) in lines {
                let line = try Named.text(chinese, english, in: language).replacingOccurrences(of: "@", with: item.prefix)
                #expect(words.contains(line), "\(key): no \(line) in \(words)")
            }
            #expect(words.allSatisfy { !$0.contains(item.prefix + "note") }, "\(key) names the note command with no notes: \(words)")
            if item.chord != nil { #expect(words.allSatisfy(isFreeOfSymbols), "\(key) shows the stored character: \(words)") }
        }
    }

    @Test(arguments: Named.chords)
    func f_withACombinationThePanelNamesCommandsAlone(item: Named.Case) throws { try Self.checkPanel(item) }

    @Test(arguments: Named.symbols)
    func f_withoutACombinationThePanelNamesCommandsWithTheCharacter(item: Named.Case) throws { try Self.checkPanel(item) }

    @Test(arguments: Named.chords)
    func i_withACombinationTheNoticeListsTheNamesAlone(item: Named.Case) throws {
        for language in try Named.languages() {
            for (count, names) in [("one", ["standup"]), ("two", ["standup", "recap"])] {
                let notice = try Self.value("\(item.name).\(language).notice.\(count)")
                #expect(names.allSatisfy(notice.contains) && Self.isFreeOfSymbols(notice), "\(item), \(language): \(notice)")
                let named = try Self.value("at.\(language).notice.\(count)")
                #expect(notice == named.replacingOccurrences(of: "@", with: ""), "\(item), \(language): \(notice)")
            }
        }
        #expect(try Self.value("\(item.name).en.notice.two").hasPrefix("standup, recap, suggestions commands from another Mac"))
    }

    @Test(arguments: Named.symbols)
    func i_withoutACombinationTheNoticeListsTheNamesWithTheCharacter(item: Named.Case) throws {
        for language in try Named.languages() {
            let one = try Self.value("\(item.name).\(language).notice.one"), two = try Self.value("\(item.name).\(language).notice.two")
            #expect(one.contains(item.stored + "standup"), "\(item), \(language): \(one)")
            #expect(two.contains(item.stored + "standup") && two.contains(item.stored + "recap"), "\(item), \(language): \(two)")
        }
        #expect(try Self.value("\(item.name).en.notice.one").hasPrefix("\(item.stored)standup, a suggestions command from another Mac"))
    }
}
