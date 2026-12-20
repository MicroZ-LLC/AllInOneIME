import AllInOneIMETestSupport
import AllInOneIMEMac
import Foundation
import Testing

struct ChromiumAppsTests {
    static func bundle(_ name: String, _ frameworks: [String], in folder: URL) throws -> URL {
        let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        for framework in frameworks {
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/Frameworks/" + framework),
                                                    withIntermediateDirectories: true)
        }
        return app
    }

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("chromium-apps-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func toldByTheFrameworksInTheBundle() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let cases: [(String, [String], Bool)] = [
            ("Slack-like", ["Electron Framework.framework", "Squirrel.framework", "Mantle.framework"], true),
            ("Chrome-like", ["Google Chrome Framework.framework"], true),
            ("Chromium-like", ["Chromium Framework.framework"], true),
            ("Edge Beta-like", ["Microsoft Edge Beta Framework.framework"], true),
            ("Brave-like", ["Brave Browser Framework.framework"], true),
            ("Vivaldi-like", ["Vivaldi Framework.framework"], true),
            ("Opera-like", ["Opera Framework.framework"], true),
            ("CEF player", ["Chromium Embedded Framework.framework"], true),
            ("Chromium renamed", ["Sparkle.framework", "MyChromiumShell.framework"], true),
            ("CEF renamed", ["CEF.framework"], true),
            ("CEF helper", ["AppCEFHelper.framework"], true),
            ("libcef", ["libcef.dylib"], true),
            ("Mojo", ["ProtobufLite.framework", "libmmmojo.dylib"], true),
            ("Mojo core", ["libmojo_core.dylib"], true),
            ("Mojo look-alike", ["libmojo.dylib", "Mojo.framework", "demojob.dylib"], false),
            ("Native", ["Sparkle.framework"], false),
            ("Look-alike", ["Operations Framework.framework", "Electronics.framework", "Arcade Framework.framework"], false),
            ("Case look-alike", ["PlaceFramework.framework", "Cefalu.framework"], false),
            ("Plain", [], false),
        ]
        for (name, frameworks, chromium) in cases {
            #expect(ChromiumApps.hasChromium(bundle: try Self.bundle(name, frameworks, in: folder)) == chromium, "\(name)")
        }
        #expect(!ChromiumApps.hasChromium(bundle: folder.appendingPathComponent("Missing.app")))
    }

    @Test func browsersByTheirBundleIDAndTheirWebApps() {
        for id in ["com.google.Chrome", "com.google.Chrome.canary", "org.chromium.Chromium", "com.microsoft.edgemac",
                   "com.brave.Browser", "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
                   "com.google.Chrome.app.abcdefghijklmnop", "com.microsoft.edgemac.app.abcdef"] {
            #expect(ChromiumApps.isBrowser(id), "\(id)")
        }
        for id in ["com.apple.Safari", "org.mozilla.firefox", "com.google.Chromecast", "com.google.Chrome.helper", "com.apple.MobileSMS"] {
            #expect(!ChromiumApps.isBrowser(id), "\(id)")
        }
    }

    @Test func eachAppIsToldOnce() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let chat = try Self.bundle("Chat", ["Electron Framework.framework"], in: folder)
        let notes = try Self.bundle("Notes", [], in: folder)
        final class Looked: @unchecked Sendable { var ids: [String] = [] }
        let looked = Looked()
        let known = ChromiumApps.Known(now: { 100 }) { id in
            looked.ids.append(id)
            return ["com.example.chat": chat, "com.example.notes": notes][id]
        }
        let ids: [String?] = ["com.example.chat", "com.example.notes", "com.example.chat", "com.google.Chrome", "com.microsoft.edgemac.Beta",
                              "com.google.Chrome.app.abcdefgh", "com.tencent.xinWeChat", "com.example.gone", "com.example.gone", nil, ""]
        #expect(ids.map(known.isChromium) == [true, false, true, true, true, true, true, false, false, false, false])
        #expect(looked.ids == ["com.example.chat", "com.example.notes", "com.example.gone"], "\(looked.ids)")
    }

    @Test func anAppNotFoundIsLookedForAgainAfterAWhile() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let chat = try Self.bundle("Chat", ["Electron Framework.framework"], in: folder)
        final class World: @unchecked Sendable {
            var now: TimeInterval = 1000
            var installed: URL?
            var looked = 0
        }
        let world = World()
        let known = ChromiumApps.Known(now: { world.now }) { id in
            world.looked += 1
            return id == "com.example.chat" ? world.installed : nil
        }
        #expect(!known.isChromium("com.example.chat") && world.looked == 1, "not found: no")
        world.installed = chat
        world.now += 10
        #expect(!known.isChromium("com.example.chat") && world.looked == 1, "within 30 seconds: no, not looked for")
        world.now += ChromiumApps.Known.retry - 10
        #expect(known.isChromium("com.example.chat") && world.looked == 2, "30 seconds on: looked for again, found")
        world.installed = nil
        world.now += 1000
        #expect(known.isChromium("com.example.chat") && world.looked == 2, "found once: kept, not looked for again")
        #expect(!known.isChromium("com.example.other") && world.looked == 3)
        world.now += 1
        #expect(!known.isChromium("com.example.other") && world.looked == 3)
    }

    @Test func whatAKeyIsMarkedWith() {
        func reader(_ text: String) -> (NSRange) -> String? {
            { range in
                let units = Array(text.utf16)
                guard range.location >= 0, NSMaxRange(range) <= units.count else { return nil }
                return String(decoding: units[range.location..<NSMaxRange(range)], as: UTF16.self)
            }
        }
        func mark(_ text: String, caret: Int, selected: Int = 0) -> ChromiumApps.KeyMark? {
            ChromiumApps.keyMark(caret: NSRange(location: caret, length: selected), read: reader(text))
        }
        #expect(mark("Hello world", caret: 6, selected: 5) == .selection(NSRange(location: 6, length: 5), "world"))
        #expect(mark("ab 👍", caret: 0, selected: 5) == .selection(NSRange(location: 0, length: 5), "ab 👍"), "from the start")
        #expect(mark("#17", caret: 3) == .character(NSRange(location: 2, length: 1), "7"))
        #expect(mark("ok 👍", caret: 5) == .character(NSRange(location: 3, length: 2), "👍"), "a surrogate pair")
        #expect(mark("👍", caret: 2) == .character(NSRange(location: 0, length: 2), "👍"), "the field's only character")
        #expect(mark("cafe\u{301}", caret: 5) == .character(NSRange(location: 3, length: 2), "e\u{301}"), "a letter and its accent")
        #expect(mark("hi 👍🏽", caret: 7) == .character(NSRange(location: 3, length: 4), "👍🏽"), "a skin tone")
        let family = "👨‍👩‍👧‍👦"
        #expect(mark("a" + family, caret: 12) == .character(NSRange(location: 1, length: 11), family), "joined by ZWJ")
        #expect(mark("flags 🇯🇵", caret: 10) == .character(NSRange(location: 6, length: 4), "🇯🇵"))
        #expect(mark("", caret: 0) == .space && mark("tail", caret: 0) == .space, "the field's start")
        let long = "a" + String(repeating: "\u{301}", count: 40)
        #expect(mark(long, caret: 41) == nil)
        #expect(ChromiumApps.keyMark(caret: NSRange(location: NSNotFound, length: 0), read: reader("abc")) == nil, "no caret")
        #expect(ChromiumApps.keyMark(caret: NSRange(location: 3, length: 0), read: { _ in nil }) == nil, "nothing read back")
        #expect(ChromiumApps.keyMark(caret: NSRange(location: 1, length: 2), read: { _ in "a" }) == nil, "the selection cut short")
        #expect(ChromiumApps.keyMark(caret: NSRange(location: 1, length: 0), read: { _ in "\u{FFFD}" }) == nil)
    }
}
