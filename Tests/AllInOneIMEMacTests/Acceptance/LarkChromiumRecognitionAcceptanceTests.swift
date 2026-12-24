import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

struct LarkChromiumRecognitionAcceptanceTests {
    static let larkID = "com.larksuite.larkApp"

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("lark-chromium-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func bundle(_ name: String, directories: [String], links: [(path: String, target: String)] = [], in folder: URL) throws -> URL {
        let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let frameworks = app.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        try fm.createDirectory(at: frameworks, withIntermediateDirectories: true)
        for directory in directories {
            try fm.createDirectory(at: frameworks.appendingPathComponent(directory, isDirectory: true), withIntermediateDirectories: true)
        }
        for link in links {
            try fm.createSymbolicLink(atPath: frameworks.appendingPathComponent(link.path).path, withDestinationPath: link.target)
        }
        return app
    }

    static func brandedChromium(_ app: String, name: String, version: String, in folder: URL) throws -> URL {
        let framework = "\(name) Framework.framework"
        return try bundle(
            app,
            directories: [
                "\(framework)/Versions/\(version)/Helpers/\(name) Helper.app/Contents/MacOS",
                "\(framework)/Versions/\(version)/Resources",
                "\(framework)/Versions/\(version)/Libraries",
                "Notification.app/Contents/MacOS",
            ],
            links: [
                (path: "\(framework)/Versions/Current", target: version),
                (path: "\(framework)/Resources", target: "Versions/Current/Resources"),
            ],
            in: folder)
    }

    @Test func larksLayoutIsToldAsChromiumAndNothingElse() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lark = try Self.brandedChromium("Lark", name: "Lark", version: "147.0.7727.149", in: folder)
        #expect(ChromiumApps.hasChromium(bundle: lark), "Lark Framework.framework/Versions/147.0.7727.149/Helpers/Lark Helper.app is not told as Chromium")
        #expect(!ChromiumApps.hasElectron(bundle: lark), "Lark's bundle is told as Electron")
        let known = ChromiumApps.Known(now: { 100 }) { $0 == Self.larkID ? lark : nil }
        #expect(known.isChromium(Self.larkID), "Lark, by its bundle id, is not Chromium")
        #expect(!known.isElectron(Self.larkID), "Lark, by its bundle id, is Electron")
        #expect(!known.isWebViewHost(Self.larkID), "Lark, by its bundle id, is a web view host")
        #expect(!known.wakesWithEnhancedUserInterface(Self.larkID), "Lark, by its bundle id, is woken with AXEnhancedUserInterface")
        #expect(known.isBrandedChromium(Self.larkID), "Lark, by the shape of its bundle, is not woken for the front-context read")
        let missing = ChromiumApps.Known(now: { 100 }) { _ in nil }
        #expect(!missing.wakesWithEnhancedUserInterface(Self.larkID), "an app with Lark's id and no bundle found is woken")
        #expect(!missing.isBrandedChromium(Self.larkID), "an app with Lark's id and no bundle found is woken: the rule names no app")
        let bare = try Self.bundle("Bare", directories: ["Sparkle.framework/Versions/B/Resources"], in: folder)
        let lacking = ChromiumApps.Known(now: { 100 }) { $0 == Self.larkID ? bare : nil }
        #expect(!lacking.wakesWithEnhancedUserInterface(Self.larkID), "an app with Lark's id whose bundle lacks the shape is woken")
        #expect(!lacking.isBrandedChromium(Self.larkID), "an app with Lark's id whose bundle lacks the shape is woken: the rule names no app")
    }

    @Test func theRuleIsGeneralAndNamesNoApp() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let acme = try Self.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        #expect(ChromiumApps.hasChromium(bundle: acme), "Acme Framework.framework/Versions/120.0.6099.71/Helpers/Acme Helper.app is not told as Chromium")
        #expect(!ChromiumApps.hasElectron(bundle: acme))
        let known = ChromiumApps.Known(now: { 100 }) { $0 == "com.example.acme" ? acme : nil }
        #expect(known.isChromium("com.example.acme"))
        #expect(!known.isElectron("com.example.acme"))
        #expect(!known.isWebViewHost("com.example.acme"))
        #expect(!known.wakesWithEnhancedUserInterface("com.example.acme"))
        #expect(known.isBrandedChromium("com.example.acme"), "an app of the branded Chromium shape under another name and id is not woken for the read")
    }

    @Test func aFrameworkNameWithSeveralWordsIsToldWhenItsHelperHasTheSameName() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Self.brandedChromium("Two Words", name: "Two Words", version: "1.2.3.4", in: folder)
        #expect(ChromiumApps.hasChromium(bundle: app), "Two Words Framework.framework/Versions/1.2.3.4/Helpers/Two Words Helper.app is not told as Chromium")
    }

    static let notChromium: [(String, [String])] = [
        ("only Versions/A", ["Acme Framework.framework/Versions/A/Resources"]),
        ("a numeric version without Helpers", ["Acme Framework.framework/Versions/1.2.3.4/Resources"]),
        ("a version that is not numeric", ["Acme Framework.framework/Versions/A/Helpers/Acme Helper.app/Contents/MacOS"]),
        ("a version of three parts", ["Acme Framework.framework/Versions/1.2.3/Helpers/Acme Helper.app/Contents/MacOS"]),
        ("a version of five parts", ["Acme Framework.framework/Versions/1.2.3.4.5/Helpers/Acme Helper.app/Contents/MacOS"]),
        ("a version with a letter", ["Acme Framework.framework/Versions/1.2.3.x/Helpers/Acme Helper.app/Contents/MacOS"]),
        ("a helper of another name", ["Acme Framework.framework/Versions/1.2.3.4/Helpers/Other Helper.app/Contents/MacOS"]),
        ("Sparkle", ["Sparkle.framework/Versions/B/Resources"]),
        ("a helper app without the framework", ["Acme Helper.app/Contents/MacOS"]),
        ("a helper app in Helpers without the framework", ["Helpers/Acme Helper.app/Contents/MacOS"]),
    ]

    @Test(arguments: notChromium.map(\.0))
    func aNativeAppWithoutTheExactShapeIsNotMisread(name: String) throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let directories = try #require(Self.notChromium.first { $0.0 == name }?.1)
        let app = try Self.bundle("Native", directories: directories, in: folder)
        #expect(!ChromiumApps.hasChromium(bundle: app), "\(name): told as Chromium")
        #expect(!ChromiumApps.hasElectron(bundle: app), "\(name): told as Electron")
        let known = ChromiumApps.Known(now: { 100 }) { $0 == "com.example.native" ? app : nil }
        #expect(!known.isChromium("com.example.native"), "\(name): Known tells Chromium")
        #expect(!known.isElectron("com.example.native"), "\(name): Known tells Electron")
        #expect(!known.isWebViewHost("com.example.native"), "\(name): Known tells a web view host")
    }

    @Test func existingKindsStayAsTheyWere() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let electron = try Self.bundle("Chat", directories: ["Electron Framework.framework/Versions/A/Helpers/Electron Helper.app",
                                                              "Squirrel.framework"], in: folder)
        let teams = try Self.bundle("Teams", directories: ["MSWebView2.framework"], in: folder)
        let known = ChromiumApps.Known(now: { 100 }) { id in ["com.example.chat": electron, "com.example.teams": teams][id] }
        #expect(known.isChromium("com.example.chat") && known.isElectron("com.example.chat") && !known.isWebViewHost("com.example.chat"))
        #expect(!known.wakesWithEnhancedUserInterface("com.example.chat"))
        #expect(known.isChromium("com.example.teams") && !known.isElectron("com.example.teams") && known.isWebViewHost("com.example.teams"))
        #expect(known.wakesWithEnhancedUserInterface("com.example.teams"))
        let weChat = ChromiumApps.Known(now: { 100 }) { _ in nil }
        #expect(weChat.isChromium("com.tencent.xinWeChat") && !weChat.isElectron("com.tencent.xinWeChat"))
        #expect(!weChat.isWebViewHost("com.tencent.xinWeChat"))
    }

    static let filler: [(String, String)] = [
        ("the placeholder and a FEFF", "Message yourself to keep a memo\u{FEFF}"),
        ("the placeholder and a zero width space", "Message yourself to keep a memo\u{200B}"),
        ("the placeholder and a word joiner", "Message yourself to keep a memo\u{2060}"),
    ]

    @Test(arguments: filler.map(\.0))
    func aFillerRightBeforeTheCaretIsAnsweredAsTheFieldsStart(name: String) throws {
        let text = try #require(Self.filler.first { $0.0 == name }?.1)
        let length = (text as NSString).length
        let caret = NSRange(location: length, length: 0)
        let mark = ChromiumApps.keyMark(caret: caret) { range in
            NSMaxRange(range) <= length ? (text as NSString).substring(with: range) : nil
        }
        #expect(mark == .space, "\(name): \(String(describing: mark))")
    }

    @Test func aFillerAloneBeforeTheCaretIsAnsweredAsTheFieldsStart() {
        for filler in ["\u{FEFF}", "\u{200B}", "\u{2060}"] {
            let mark = ChromiumApps.keyMark(caret: NSRange(location: 1, length: 0)) { $0 == NSRange(location: 0, length: 1) ? filler : nil }
            #expect(mark == .space, "U+\(String(filler.unicodeScalars.first?.value ?? 0, radix: 16)): \(String(describing: mark))")
        }
    }

    @Test func aLetterBeforeTheCaretIsStillTheCharacter() {
        let text = "Message yourself to keep a memo" as NSString
        let caret = NSRange(location: text.length, length: 0)
        let mark = ChromiumApps.keyMark(caret: caret) { NSMaxRange($0) <= text.length ? text.substring(with: $0) : nil }
        #expect(mark == .character(NSRange(location: text.length - 1, length: 1), "o"), "\(String(describing: mark))")
    }

    @Test func aJoinerBeforeTheCaretIsStillACharacter() {
        for joiner in ["\u{200D}", "\u{200C}"] {
            let text = "a" + joiner
            let length = (text as NSString).length
            let mark = ChromiumApps.keyMark(caret: NSRange(location: length, length: 0)) { range in
                NSMaxRange(range) <= length ? (text as NSString).substring(with: range) : nil
            }
            #expect(mark != .space, "U+\(String(joiner.unicodeScalars.first?.value ?? 0, radix: 16)) taken as a filler")
        }
    }
}
