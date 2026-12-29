import AllInOneIMECore
import Foundation

enum LivePlugins {
    private static var cached: (at: Date, result: (plugins: [InstalledPlugin], skipped: [PluginStore.Skipped]))?
    private static var scanning = false
    private static var scanAgain = false
    private static var waiting: [() -> Void] = []

    static func current(rescan: Bool = false) -> [InstalledPlugin] {
        guard rescan else {
            if cached.map({ Date().timeIntervalSince($0.at) >= 30 }) ?? true { scanInBackground() }
            return cached?.result.plugins ?? []
        }
        let result = PluginStore.load()
        cached = (Date(), result)
        found(result.plugins)
        return result.plugins
    }

    static func rescan(scanned: @escaping () -> Void) {
        waiting.append(scanned)
        if scanning { scanAgain = true } else { scanInBackground() }
    }

    private static func scanInBackground() {
        guard !scanning else { return }
        scanning = true
        let started = Date()
        DispatchQueue.global(qos: .utility).async {
            let result = PluginStore.load()
            DispatchQueue.main.async {
                if (cached?.at ?? .distantPast) < started {
                    let before = cached?.result.plugins
                    cached = (Date(), result)
                    found(result.plugins)
                    if before != result.plugins { changed() }
                }
                scanning = false
                if scanAgain {
                    scanAgain = false
                    scanInBackground()
                    return
                }
                let done = waiting
                waiting = []
                done.forEach { $0() }
            }
        }
    }

    static var found: ([InstalledPlugin]) -> Void = { _ in }
    static var changed: () -> Void = {}

    static func prepare() {
        _ = current()
    }
}

enum CommandUsageStore {
    private static let key = "commandUsage"
    static var usage: CommandUsage = {
        let renamed = UserDefaults.standard.bool(forKey: renamedKey)
        UserDefaults.standard.set(true, forKey: renamedKey)
        guard let data = UserDefaults.standard.data(forKey: key),
              var usage = try? JSONDecoder().decode(CommandUsage.self, from: data) else { return CommandUsage() }
        if !renamed {
            usage.migrateRenamed(from: "claude", to: "agent")
            if let data = try? JSONEncoder().encode(usage) { UserDefaults.standard.set(data, forKey: key) }
        }
        return usage
    }()
    private static let renamedKey = "commandUsageRenamedClaudeToAgent"

    static func save(_ new: CommandUsage) {
        usage = new
        if let data = try? JSONEncoder().encode(new) { UserDefaults.standard.set(data, forKey: key) }
    }
}

enum LiveConfig {
    private static var cached: (url: URL, date: Date?, config: Config?)?

    static var current: Config { currentIfValid ?? .default }

    static let parsedOnKeyBytes: Int64 = 64 * 1024

    static var currentIfValid: Config? {
        let url = Config.defaultURL
        let date = modificationDate(url)
        settled = true
        if let cached, cached.url == url, cached.date == date { return cached.config }
        if let cached, cached.url == url, FileDate.size(url.path) ?? 0 > parsedOnKeyBytes {
            readLater(url)
            settled = false
            return cached.config
        }
        let config = try? Config.load(from: url)
        cached = (url, date, config)
        if config != nil { parsedAnew() }
        return config
    }

    private static var settled = true

    static var latest: (config: Config?, settled: Bool) {
        let config = currentIfValid
        return (config, settled)
    }

    private static var readingLater = false
    private static var afterRead: [() -> Void] = []

    static func whenRead(_ body: @escaping () -> Void) {
        guard readingLater else { return body() }
        afterRead.append(body)
    }

    @MainActor static func settle() async {
        while !isRead(Config.defaultURL) { await withCheckedContinuation { read in whenRead { read.resume() } } }
    }

    private static func isRead(_ url: URL) -> Bool {
        if let cached, cached.url == url, cached.date == modificationDate(url) { return true }
        readLater(url)
        return false
    }

    private static func readLater(_ url: URL) {
        guard !readingLater else { return }
        readingLater = true
        DispatchQueue.global(qos: .userInitiated).async {
            let date = modificationDate(url)
            let read = read(url)
            DispatchQueue.main.async {
                readingLater = false
                if let read {
                    take(read)
                } else if modificationDate(url) == date {
                    cached = (url, date, nil)
                }
                let waiting = afterRead
                afterRead = []
                waiting.forEach { $0() }
            }
        }
    }

    static var parsedAnew: () -> Void = {}

    static func read(_ url: URL) -> (url: URL, date: Date?, config: Config)? {
        let date = modificationDate(url)
        guard let config = try? Config.load(from: url), modificationDate(url) == date else { return nil }
        return (url, date, config)
    }

    static func take(_ read: (url: URL, date: Date?, config: Config)) {
        guard read.url == Config.defaultURL, modificationDate(read.url) == read.date else { return }
        let known = cached.map { $0.url == read.url && $0.date == read.date && $0.config != nil } ?? false
        cached = (read.url, read.date, read.config)
        if !known { parsedAnew() }
    }

    fileprivate static func modificationDate(_ url: URL) -> Date? { FileDate.followingLink(url.path) }
}

enum LiveJargon {
    private static let follower = FileFollower<[JargonEntry]>(every: 2, date: { FileDate.followingLink($0.path) }) { url in
        FileDate.own(url.path) == nil ? [] : JargonLibrary.load(from: url)
    }

    private static let shownInSettings = Locked(initialState: false)

    static func entries(for config: Config) -> [JargonEntry] {
        follower.value(config.jargonURL) ?? []
    }

    static var listExists: Bool {
        get { shownInSettings.withLock { $0 } }
        set { shownInSettings.withLock { $0 = newValue } }
    }

    static func take(url: URL, date: Date?, entries: [JargonEntry]) {
        follower.take(url, date: date, value: entries)
    }
}

enum FileDate {
    static func own(_ path: String) -> Date? {
        var info = stat()
        return lstat(path, &info) == 0 ? modified(info) : nil
    }

    static func followingLink(_ path: String) -> Date? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        let own = modified(info)
        guard info.st_mode & S_IFMT == S_IFLNK, stat(path, &info) == 0 else { return own }
        return own.addingTimeInterval(modified(info).timeIntervalSince1970)
    }

    private static func modified(_ info: stat) -> Date {
        let time = info.st_mtimespec
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }

    static func size(_ path: String) -> Int64? {
        var info = stat()
        guard stat(path, &info) == 0 || lstat(path, &info) == 0 else { return nil }
        return Int64(info.st_size)
    }
}
