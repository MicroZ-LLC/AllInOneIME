import Foundation

public final class AppIndex: @unchecked Sendable {
    public struct App: Equatable, Sendable {
        public var path: String
        public var chinese: String?
        public var names: [String]
        public var isPlace: Bool
        public var spelled: [String]
        public var bundleID: String?

        public init(path: String, chinese: String? = nil, names: [String], isPlace: Bool = false, bundleID: String? = nil) {
            self.path = path
            self.chinese = chinese
            self.names = names
            self.isPlace = isPlace
            self.bundleID = bundleID
            spelled = names.filter(\.containsHan).flatMap(AppIndex.spellings).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
    }

    public static func spellings(_ name: String) -> [String] {
        guard name.containsHan,
            let latin = name.applyingTransform(.mandarinToLatin, reverse: false)?
                .applyingTransform(.stripDiacritics, reverse: false)?.lowercased()
        else { return [] }
        let syllables = latin.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        guard !syllables.isEmpty else { return [] }
        let whole = syllables.joined(), initials = String(syllables.compactMap(\.first))
        return whole == initials ? [whole] : [whole, initials]
    }

    public static let standardFolders = [
        "/Applications", "/Applications/Utilities", "/System/Applications",
        "/System/Applications/Utilities", "~/Applications",
    ]
    public static let standardApps = ["/System/Library/CoreServices/Finder.app"]

    public static let shared = AppIndex()

    private let folders: [String]
    private let extraApps: [String]
    private let home: String?
    private let finderNames: @Sendable (_ language: String) -> [String: String]
    private let recheckInterval: TimeInterval
    private let lock = NSLock()
    private var built: (apps: [App], folders: [String: Date?], checked: Date)?
    private var builtExternal = false
    private let disks: ExternalDisks
    private let mounts: @Sendable () -> Mounts

    public init(
        folders: [String] = standardFolders, apps: [String] = standardApps, home: String? = NSHomeDirectory(),
        finderNames: @escaping @Sendable (_ language: String) -> [String: String] = AppIndex.systemFinderNames,
        recheckInterval: TimeInterval = 30, disks: ExternalDisks = .shared,
        mounts: @escaping @Sendable () -> Mounts = { Mounts() }
    ) {
        self.disks = disks
        self.mounts = mounts
        self.folders = folders.map { ($0 as NSString).expandingTildeInPath }
        self.extraApps = apps
        self.home = home
        self.finderNames = finderNames
        self.recheckInterval = recheckInterval
    }

    public func apps(now: Date = Date()) -> [App] {
        lock.withLock {
            let external = disks.areSearched
            if let built, builtExternal == external {
                if now.timeIntervalSince(built.checked) < recheckInterval { return built.apps }
                if built.folders.allSatisfy({ Self.modificationDate($0.key) == $0.value }) {
                    self.built?.checked = now
                    return built.apps
                }
            }
            let mounts = external ? nil : self.mounts()
            let scan = Self.scan(folders) { mounts?.isOnInternalDisk($0) ?? true }
            let scanned = Set(scan.apps.map(\.path))
            let extra = extraApps.filter { !scanned.contains($0) && Self.isDirectory($0) }.map(Self.app(at:))
            let all = scan.apps + extra + (home.map { Self.places(home: $0, finderNames: finderNames) } ?? [])
            built = (all, scan.folders, now)
            builtExternal = external
            return all
        }
    }

    static func scan(_ roots: [String], reads: (String) -> Bool = { _ in true }) -> (apps: [App], folders: [String: Date?]) {
        var apps: [App] = [], seen = Set<String>(), looked: [String: Date?] = [:], inside: [String] = []
        func look(in folder: String, isRoot: Bool) {
            guard looked[folder] == nil, reads(folder) else { return }
            looked[folder] = .some(modificationDate(folder))
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            for entry in entries.sorted() where !entry.hasPrefix(".") {
                let path = (folder as NSString).appendingPathComponent(entry)
                guard reads(path), isDirectory(path) else { continue }
                if (entry as NSString).pathExtension.lowercased() == "app" {
                    if seen.insert(path).inserted { apps.append(app(at: path)) }
                } else if isRoot {
                    inside.append(path)
                }
            }
        }
        for root in roots { look(in: root, isRoot: true) }
        for folder in inside { look(in: folder, isRoot: false) }
        return (apps, looked)
    }

    static func app(at path: String) -> App {
        let fileName = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        var contents = path + "/Contents", resources = contents + "/Resources"
        let wrapped = path + "/WrappedBundle"
        if !FileManager.default.fileExists(atPath: contents + "/Info.plist"),
            FileManager.default.fileExists(atPath: wrapped + "/Info.plist")
        {
            contents = wrapped
            resources = wrapped
        }
        let plist = dictionary(at: contents + "/Info.plist"), info = bundleNames(plist)
        let table = dictionary(at: resources + "/InfoPlist.loctable")
        func names(_ languages: [String]) -> [String] {
            languages.flatMap { language in
                bundleNames(table[language] as? [String: Any] ?? dictionary(at: resources + "/\(language).lproj/InfoPlist.strings"))
            }
        }
        let english = names(["en", "English", "en_US", "en-US"])
        let simplified = names(["zh-Hans", "zh_CN", "zh-CN", "zh"])
        let traditional = names(["zh-Hant", "zh_TW", "zh-TW", "zh_HK", "zh-HK"])
        let base = names(["Base"])
        let chinese = simplified.first ?? (info + base).first(where: \.containsHan)
        var seen = Set<String>()
        let all = ([fileName] + info + english + simplified + traditional + base).filter { seen.insert(folded($0)).inserted }
        return App(path: path, chinese: chinese, names: all, bundleID: plist["CFBundleIdentifier"] as? String)
    }

    static func placePaths(home: String) -> [(path: String, key: String)] {
        let inHome = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public", "Applications"]
        return [(home, "Home")] + inHome.map { ((home as NSString).appendingPathComponent($0), $0) }
            + [("/Applications", "Applications")]
    }

    public static func places(home: String, finderNames: (_ language: String) -> [String: String]) -> [App] {
        let english = finderNames("en"), simplified = finderNames("zh_CN")
        let traditional = [finderNames("zh_TW"), finderNames("zh_HK")]
        return placePaths(home: home).filter { isDirectory($0.path) }.map { place in
            let chinese = simplified[place.key] ?? fallbackNames[place.key]
            let localized = [english[place.key] ?? place.key, chinese] + traditional.map { $0[place.key] }
            var seen = Set<String>()
            let names =
                ([(place.path as NSString).lastPathComponent, FileManager.default.displayName(atPath: place.path)]
                + localized.compactMap { $0 }).filter { !$0.isEmpty && seen.insert(folded($0)).inserted }
            return App(path: place.path, chinese: place.key == "Home" ? nil : chinese, names: names, isPlace: true)
        }
    }

    static let fallbackNames = [
        "Home": "个人", "Desktop": "桌面", "Documents": "文稿", "Downloads": "下载", "Pictures": "图片",
        "Movies": "影片", "Music": "音乐", "Public": "公共", "Applications": "应用程序",
    ]

    public static func systemFinderNames(_ language: String) -> [String: String] {
        let folders = "/System/Library/CoreServices/SystemFolderLocalizations/\(language).lproj/SystemFolderLocalizations.strings"
        let finder = "/System/Library/CoreServices/Finder.app/Contents/Resources/\(language).lproj/Localizable.strings"
        var names = dictionary(at: folders).compactMapValues { $0 as? String }
        names["Home"] = dictionary(at: finder)["Home"] as? String
        return names
    }

    static func folded(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func bundleNames(_ strings: [String: Any]) -> [String] {
        ["CFBundleDisplayName", "CFBundleName"].compactMap {
            (strings[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    static func dictionary(at path: String) -> [String: Any] {
        guard let data = FileManager.default.contents(atPath: path),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [:] }
        return plist
    }

    static func modificationDate(_ path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
