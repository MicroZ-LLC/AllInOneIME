import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct InstallerMagicKeyAcceptanceTests {
    typealias Named = MagicKeyNamed

    static let was = (chinese: "按 Ctrl+空格 切换到它。在任意输入框的行首打 @，后面想说什么就打什么，再从列出的事里选一个，回车执行。第一次用时登录 AllInOneIME 云（每天 200 次免费）；在支持 Apple 智能的 Mac 上也可以用它，不用账号。",
                      english: "Press Ctrl+Space to switch to it. At the start of a line in any text field, type @, then whatever you want, and pick what to do from the list; Return does it. The first time, sign in to AllInOneIME Cloud (200 free requests a day); or, on a Mac with Apple Intelligence, use it with no account.")

    static let anyField = ["en": "In any text field", "zh-Hans": "在任意输入框", "zh-Hant": "在任意輸入框", "de": "in einem beliebigen Textfeld",
                           "es": "En cualquier campo de texto", "fr": "Dans n’importe quel champ de texte", "ja": "どの入力欄でも",
                           "ko": "아무 입력란에서나", "pt-BR": "Em qualquer campo de texto"]

    static func value(_ key: String) throws -> String {
        try #require(try Named.installer.get()[key], "the installer's child said nothing of \(key)")
    }

    @Test(arguments: Named.chords)
    func n_withACombinationTheTextNamesItAndSaysInAnyTextField(item: Named.Case) throws {
        for language in try Named.languages() {
            let text = try Self.value("\(item.name).\(language).details")
            #expect(text.contains(item.key(language)), "\(item), \(language): \(text)")
            #expect(text.contains(try #require(Self.anyField[language], "no words for \(language)")), "\(item), \(language): \(text)")
            #expect(!text.contains("@") && !text.contains("~") && !text.contains("%"), "\(item), \(language): \(text)")
        }
    }

    @Test func n_everyLanguageHasItsOwnText() throws {
        let languages = try Named.languages()
        let texts = try languages.map { try Self.value("commandSpaceOverAt.\($0).details") }
        #expect(Set(texts).count == languages.count, "a language shows another's text: \(texts)")
    }

    @Test(arguments: Named.symbols)
    func n_withoutACombinationTheTextIsWhatItWas(item: Named.Case) throws {
        for language in try Named.languages() {
            let was = try Named.text(Self.was.chinese, Self.was.english, in: language).replacingOccurrences(of: "@", with: item.stored)
            #expect(try Self.value("\(item.name).\(language).details") == was, "\(item), \(language)")
            #expect(try Self.value("\(item.name).\(language).unsaid") == was, "\(item), \(language)")
        }
    }

    @Test func n_theInstallerTellsTheTextTheCombination() throws {
        let code = try AuditCSource.code("Sources/AllInOneIMEInstaller/main.swift")
        #expect(code.range(of: #"installedDetails\([^\n]*\bchord:[^\n]*\bmagicChord\b"#, options: .regularExpression) != nil,
                "the installer's window isn't told the combination")
    }
}
