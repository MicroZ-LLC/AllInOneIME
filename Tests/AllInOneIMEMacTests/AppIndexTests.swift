import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

struct AppIndexTests {
    let root: URL

    init() throws {
        root = TestScratch.temporary("AppIndexTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func plist(_ dictionary: [String: Any], at path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: dictionary, format: .binary, options: 0).write(to: url)
    }

    func strings(_ text: String, at path: String, encoding: String.Encoding = .utf8) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.data(using: encoding)!.write(to: url)
    }

    func makeApps() throws {
        try plist(["CFBundleDisplayName": "Calculator", "CFBundleName": "Calculator"], at: "Calculator.app/Contents/Info.plist")
        try plist(["zh_CN": ["CFBundleDisplayName": "计算器", "CFBundleName": "计算器"], "zh_TW": ["CFBundleDisplayName": "計算機"],
                   "de": ["CFBundleDisplayName": "Rechner"], "LocProvenance": ["zh_CN": 1]],
                  at: "Calculator.app/Contents/Resources/InfoPlist.loctable")
        try plist(["CFBundleDisplayName": "FindMy"], at: "FindMy.app/Contents/Info.plist")
        try plist(["en": ["CFBundleDisplayName": "Find My"], "zh_CN": ["CFBundleDisplayName": "查找"]],
                  at: "FindMy.app/Contents/Resources/InfoPlist.loctable")
        try plist(["CFBundleDisplayName": "WeChat", "CFBundleName": "WeChat"], at: "WeChat.app/Contents/Info.plist")
        try strings("\"CFBundleDisplayName\" = \"微信\";\n\"NSCameraUsageDescription\" = \"…\";\n",
                    at: "WeChat.app/Contents/Resources/zh-Hans.lproj/InfoPlist.strings", encoding: .utf16)
        try strings("/* Localized */\n\"CFBundleName\" = \"微信\";\n", at: "WeChat.app/Contents/Resources/zh-Hant.lproj/InfoPlist.strings")
        try plist(["CFBundleName": "Terminal"], at: "Utilities/Terminal.app/Contents/Info.plist")
        try plist(["zh_CN": ["CFBundleName": "终端"]], at: "Utilities/Terminal.app/Contents/Resources/InfoPlist.loctable")
        try plist(["CFBundleName": "Deep"], at: "Games/More/Deep.app/Contents/Info.plist")
        try plist(["CFBundleDisplayName": "小红书", "CFBundleName": "discover"], at: "rednote.app/Wrapper/discover.app/Info.plist")
        try strings("\"CFBundleDisplayName\" = \"rednote\";", at: "rednote.app/Wrapper/discover.app/en.lproj/InfoPlist.strings")
        try FileManager.default.createSymbolicLink(atPath: root.appendingPathComponent("rednote.app/WrappedBundle").path,
                                                   withDestinationPath: "Wrapper/discover.app")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Plain.app/Contents"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".Hidden.app/Contents"), withIntermediateDirectories: true)
        try strings("not an app", at: "notes.app.txt")
    }

    func apps(_ index: AppIndex, now: Date) -> [String: AppIndex.App] {
        Dictionary(index.apps(now: now).map { (($0.path as NSString).lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
    }

    @Test func knowsEveryNameOfEachApp() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeApps()
        let index = AppIndex(folders: [root.path, root.appendingPathComponent("Utilities").path, root.path + "/Missing"],
                             apps: [], home: nil)
        let all = index.apps(now: Date())
        #expect(all.map { ($0.path as NSString).lastPathComponent }.sorted()
            == ["Calculator.app", "FindMy.app", "Plain.app", "Terminal.app", "WeChat.app", "rednote.app"])
        let apps = apps(index, now: Date())
        #expect(apps["Calculator.app"] == AppIndex.App(path: root.path + "/Calculator.app", chinese: "计算器",
                                                       names: ["Calculator", "计算器", "計算機"]))
        #expect(apps["FindMy.app"]?.chinese == "查找" && apps["FindMy.app"]?.names == ["FindMy", "Find My", "查找"])
        #expect(apps["WeChat.app"]?.chinese == "微信" && apps["WeChat.app"]?.names == ["WeChat", "微信"])
        #expect(apps["Terminal.app"]?.chinese == "终端" && apps["Terminal.app"]?.path == root.path + "/Utilities/Terminal.app")
        #expect(apps["rednote.app"] == AppIndex.App(path: root.path + "/rednote.app", chinese: "小红书",
                                                    names: ["rednote", "小红书", "discover"]))
        #expect(apps["Plain.app"] == AppIndex.App(path: root.path + "/Plain.app", names: ["Plain"]))
        #expect(all.allSatisfy { !$0.isPlace })
        let found = all.map { FileSearchRanking.Found(path: $0.path, names: $0.names) }
        func open(_ query: String) -> [String] {
            FileSearchRanking.search(query, limit: 8, history: OpenHistory(), apps: found, isCandidate: { _ in true },
                                     byName: { _ in [] }, byContent: { _ in [] })
                .map { ($0.path as NSString).lastPathComponent }
        }
        #expect(open("计算器") == ["Calculator.app"] && open("計算機") == ["Calculator.app"] && open("calc") == ["Calculator.app"])
        #expect(open("微信") == ["WeChat.app"] && open("小红书") == ["rednote.app"] && open("终端") == ["Terminal.app"])
        #expect(open("find my") == ["FindMy.app"] && open("utilities 终端") == ["Terminal.app"])
    }

    @Test func isBuiltAgainOnlyWhenAFolderChanged() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeApps()
        let index = AppIndex(folders: [root.path], apps: [], home: nil, recheckInterval: 30)
        let start = Date()
        #expect(apps(index, now: start)["WeChat.app"]?.chinese == "微信")
        try strings("\"CFBundleDisplayName\" = \"微信 2\";", at: "WeChat.app/Contents/Resources/zh-Hans.lproj/InfoPlist.strings")
        #expect(apps(index, now: start.addingTimeInterval(31))["WeChat.app"]?.chinese == "微信")
        try plist(["CFBundleName": "Notes"], at: "Notes.app/Contents/Info.plist")
        #expect(apps(index, now: start.addingTimeInterval(40))["Notes.app"] == nil)
        let rebuilt = apps(index, now: start.addingTimeInterval(62))
        #expect(rebuilt["Notes.app"] != nil && rebuilt["WeChat.app"]?.chinese == "微信 2")
        try plist(["CFBundleName": "Console"], at: "Utilities/Console.app/Contents/Info.plist")
        #expect(apps(index, now: start.addingTimeInterval(93))["Console.app"] != nil)
        try FileManager.default.removeItem(at: root.appendingPathComponent("Notes.app"))
        #expect(apps(index, now: start.addingTimeInterval(124))["Notes.app"] == nil)
    }

    @Test func aMissingFolderThatAppearsIsLookedIn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let later = root.appendingPathComponent("Applications")
        let index = AppIndex(folders: [later.path], apps: [], home: nil)
        let start = Date()
        #expect(index.apps(now: start).isEmpty)
        try plist(["CFBundleName": "Safari"], at: "Applications/Safari.app/Contents/Info.plist")
        #expect(index.apps(now: start.addingTimeInterval(31)).map(\.names) == [["Safari"]])
    }

    @Test func findsFinderOutsideTheAppFolders() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(AppIndex.standardApps == ["/System/Library/CoreServices/Finder.app"])
        try plist(["CFBundleName": "Finder"], at: "CoreServices/Finder.app/Contents/Info.plist")
        try plist(["zh_CN": ["CFBundleDisplayName": "访达"], "zh_TW": ["CFBundleName": "Finder"]],
                  at: "CoreServices/Finder.app/Contents/Resources/InfoPlist.loctable")
        try plist(["CFBundleName": "Notes"], at: "Applications/Notes.app/Contents/Info.plist")
        let finder = root.path + "/CoreServices/Finder.app"
        let index = AppIndex(folders: [root.path + "/Applications"],
                             apps: [finder, root.path + "/Applications/Notes.app", root.path + "/Gone.app"], home: nil)
        let all = index.apps(now: Date())
        #expect(all.map(\.path) == [root.path + "/Applications/Notes.app", finder])
        #expect(all.last == AppIndex.App(path: finder, chinese: "访达", names: ["Finder", "访达"]))
        let found = all.map { FileSearchRanking.Found(path: $0.path, names: $0.names) }
        for query in ["访达", "finder", "FIND"] {
            let listed = FileSearchRanking.search(query, limit: 8, history: OpenHistory(), apps: found,
                                                  isCandidate: { !$0.contains("/CoreServices/") },
                                                  byName: { _ in [] }, byContent: { _ in [] })
            #expect(listed.map(\.path) == [finder], "\(query)")
        }
    }

    static let finderNames: [String: [String: String]] = [
        "en": ["Home": "Home", "Desktop": "Desktop", "Downloads": "Downloads", "Applications": "Applications"],
        "zh_CN": ["Home": "个人", "Desktop": "桌面", "Downloads": "下载", "Applications": "应用程序"],
        "zh_TW": ["Home": "個人專屬", "Downloads": "下載項目", "Applications": "應用程式"],
        "zh_HK": ["Downloads": "下載項目"],
    ]

    @Test func listsTheStandardFoldersUnderTheirFinderNames() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let home = root.appendingPathComponent("me").path
        for folder in ["Desktop", "Downloads", "Documents", "Music"] {
            try FileManager.default.createDirectory(atPath: home + "/" + folder, withIntermediateDirectories: true)
        }
        try strings("not a folder", at: "me/Pictures")
        let places = AppIndex.places(home: home) { Self.finderNames[$0] ?? [:] }
        let byName = Dictionary(places.map { (($0.path as NSString).lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
        #expect(places.map(\.path) == [home, home + "/Desktop", home + "/Documents", home + "/Downloads", home + "/Music", "/Applications"])
        #expect(places.allSatisfy { $0.isPlace })
        #expect(byName["Downloads"] == AppIndex.App(path: home + "/Downloads", chinese: "下载", names: ["Downloads", "下载", "下載項目"],
                                                     isPlace: true))
        #expect(byName["Applications"]?.chinese == "应用程序" && byName["Applications"]?.names == ["Applications", "应用程序", "應用程式"])
        #expect(byName["Documents"]?.chinese == "文稿" && byName["Documents"]?.names == ["Documents", "文稿"])
        #expect(byName["Music"]?.names == ["Music", "音乐"])
        #expect(byName["me"] == AppIndex.App(path: home, names: ["me", "Home", "个人", "個人專屬"], isPlace: true))
        let fallback = AppIndex.places(home: home) { _ in [:] }
        #expect(fallback.first { $0.path.hasSuffix("/Downloads") }?.names == ["Downloads", "下载"])
        #expect(fallback.first?.names == ["me", "Home", "个人"] && fallback.first?.chinese == nil)
        let index = AppIndex(folders: [], apps: [], home: home, finderNames: { Self.finderNames[$0] ?? [:] })
        let found = index.apps(now: Date()).map { FileSearchRanking.Found(path: $0.path, names: $0.names, isPlace: $0.isPlace) }
        var contentSearches = 0
        func open(_ query: String, spotlight: [FileSearchRanking.Found] = []) -> [String] {
            FileSearchRanking.search(query, limit: 8, history: OpenHistory(), apps: found, isCandidate: { $0.hasPrefix(home + "/") },
                                     byName: { _ in spotlight },
                                     byContent: { _ in contentSearches += 1; return [FileSearchRanking.Found(path: home + "/mentions it.md")] })
                .map(\.path)
        }
        #expect(open("下载") == [home + "/Downloads"] && open("下載項目") == [home + "/Downloads"])
        #expect(open("downloads", spotlight: [FileSearchRanking.Found(path: home + "/Downloads/downloads.txt",
                                                                       lastUsed: Date())]) == [home + "/Downloads", home + "/Downloads/downloads.txt"])
        #expect(open("桌面") == [home + "/Desktop"] && open("个人") == [home] && open("应用程序") == ["/Applications"])
        #expect(contentSearches == 0)
        #expect(open("音乐会") == [home + "/mentions it.md"] && contentSearches == 1)
    }

    @Test func readsFinderNamesFromMacOS() {
        let simplified = AppIndex.systemFinderNames("zh_CN"), english = AppIndex.systemFinderNames("en")
        #expect(simplified["Downloads"] == "下载" && simplified["Documents"] == "文稿" && simplified["Applications"] == "应用程序")
        #expect(simplified["Home"] == "个人" && english["Home"] == "Home" && english["Desktop"] == "Desktop")
        #expect(AppIndex.systemFinderNames("xx").isEmpty)
    }
}
