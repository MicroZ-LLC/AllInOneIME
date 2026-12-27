import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
final class ExtensionSourceController: ObservableObject {
    static let shared = OffMainPublishLog.watched(ExtensionSourceController())

    @Published private(set) var statuses: [String: ExtensionSourceStatus] = [:]
    @Published private(set) var busy: Set<String> = []

    var root = ExtensionSources.directory {
        didSet { ExtensionSourceGate.root = root }
    }
    var git: (any GitRunning)?
    var trashItem: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    var loadSources: () -> [ExtensionSource] = { LiveConfig.current.extensionSources }
    private var timer: Timer?

    private init() {}

    func manager() async -> ExtensionSourceManager {
        if git == nil {
            git = await Task.detached { await ProcessGitRunner.user() }.value
        }
        return ExtensionSourceManager(root: root, git: git!, trashItem: trashItem)
    }

    private var plainManager: ExtensionSourceManager {
        ExtensionSourceManager(root: root, git: git ?? ProcessGitRunner(environment: [:]), trashItem: trashItem)
    }

    var statusFile: URL { root.appendingPathComponent(ExtensionSources.statusFileName) }

    func reload() {
        let read = ExtensionSourceStatus.load(from: statusFile)
        if read != statuses { statuses = read }
    }

    func setStatus(_ status: ExtensionSourceStatus?, for url: String) {
        statuses[url] = status
        do {
            try ExtensionSourceStatus.save(statuses, to: statusFile)
        } catch {
            log.error("extension sources: couldn't save their status: \(String(describing: error), privacy: .public)")
        }
    }

    func updateCount(for sources: [ExtensionSource]) -> Int {
        sources.filter { $0.pin == nil }.reduce(0) { count, source in
            guard let status = statuses[source.url], ExtensionSources.isTrusted(source, status) else { return count }
            return count + status.updates.count
        }
    }

    nonisolated static let changedNotification = Notification.Name("com.allinoneime.inputmethod.AllInOneIME.extensionSourcesChanged")

    nonisolated static func postChanged() {
        DistributedNotificationCenter.default().postNotificationName(
            changedNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }

    func show(_ shown: [String: ExtensionSourceStatus]) {
        statuses = shown
    }

    func start() {
        let manager = plainManager
        DispatchQueue.global(qos: .utility).async { manager.removeLeftovers() }
        reload()
        quarantineConfigFile()
        DistributedNotificationCenter.default().addObserver(forName: Self.changedNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                ExtensionSourceController.shared.reload()
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + ExtensionSources.firstCheckDelay) { [weak self] in
            self?.checkAll(automatic: true)
        }
        timer = Timer.scheduledTimer(withTimeInterval: ExtensionSources.checkInterval, repeats: true) { _ in
            MainActor.assumeIsolated { ExtensionSourceController.shared.checkAll(automatic: true) }
        }
    }

    func checkAll(automatic: Bool) {
        let due = loadSources().filter { ExtensionSources.shouldCheck($0, status: statuses[$0.url], automatic: automatic) }
        guard !due.isEmpty else { return }
        Task {
            for source in due { await check(source, automatic: automatic) }
        }
    }

    @discardableResult
    func perform(
        _ source: ExtensionSource, automatic: Bool = false,
        _ work: @escaping @Sendable (ExtensionSourceManager, ExtensionSourceStatus) async throws -> ExtensionSourceStatus
    ) async -> Error? {
        guard !busy.contains(source.url) else { return SourceBusy() }
        guard let status = statuses[source.url] else { return ExtensionSourceError.notTrusted }
        busy.insert(source.url)
        defer { busy.remove(source.url) }
        let manager = await manager()
        do {
            let updated = try await work(manager, status)
            reload()
            setStatus(updated, for: source.url)
            return nil
        } catch {
            reload()
            var failed = statuses[source.url] ?? status
            failed.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if case ExtensionSourceError.notFastForward = error { failed.fastForward = false }
            setStatus(failed, for: source.url)
            let folder = ExtensionSources.folderName(for: source.url), said = failed.error ?? ""
            if automatic {
                log.debug("extension source \(folder, privacy: .public), checked by itself: \(said, privacy: .public)")
            } else {
                log.error("extension source \(folder, privacy: .public): \(said, privacy: .public)")
            }
            return error
        }
    }

    func check(_ source: ExtensionSource, automatic: Bool = false) async {
        let before = statuses[source.url]?.updates.count ?? 0
        await perform(source, automatic: automatic) { try await $0.check(source, $1) }
        let after = statuses[source.url]?.updates.count ?? 0
        if after > before {
            log.notice("extension source \(ExtensionSources.folderName(for: source.url), privacy: .public): \(after) updates")
        }
    }

    func update(_ source: ExtensionSource) async {
        await perform(source) { try await $0.update(source, $1) }
    }

    func pin(_ source: ExtensionSource, to pin: String?) async -> Error? {
        if let pin {
            return await perform(source) { try await $0.pin(source, to: pin, $1) }
        }
        let following = ExtensionSource(
            url: source.url, path: source.path, branch: source.branch, pin: nil,
            autoCheck: source.autoCheck, authHint: source.authHint, trustUpdates: source.trustUpdates)
        return await perform(following) { try await $0.update(following, $1) }
    }

    func stageForReview(_ source: ExtensionSource) async throws -> ExtensionSourceManager.Clone {
        busy.insert(source.url)
        defer { busy.remove(source.url) }
        return try await manager().stage(source)
    }

    func install(_ staged: ExtensionSourceManager.Clone) throws {
        let installed = try plainManager.install(staged)
        reload()
        var status = installed.status
        status.trusted = true
        setStatus(status, for: status.url)
    }

    func discard(_ staged: ExtensionSourceManager.Clone) {
        plainManager.discard(staged)
    }

    func remove(_ source: ExtensionSource) -> Error? {
        var failure: Error?
        do {
            try plainManager.trash(source)
        } catch {
            failure = error
            log.error("extension source: couldn't move the clone to the Trash: \(String(describing: error), privacy: .public)")
        }
        reload()
        setStatus(nil, for: source.url)
        return failure
    }

    func quarantineConfigFile(_ url: URL = Config.defaultURL) {
        guard let removed = try? ExtensionSources.quarantineConfigFile(at: url, statuses: statuses, root: root),
            !removed.isEmpty
        else { return }
        log.notice("extension sources: \(removed.count) unreviewed folder(s) taken out of the load list")
    }
}

struct SourceBusy: LocalizedError {
    var errorDescription: String? { tr("这个来源正在处理别的事，稍后再试。", "This source is busy with something else; try again in a moment.") }
}

enum ExtensionSourceGate {
    nonisolated(unsafe) private static var cachedStatuses: (url: URL, date: Date?, statuses: [String: ExtensionSourceStatus])?
    nonisolated(unsafe) private static var cachedFolders: (key: FoldersKey, folders: [ExtensionStore.Folder])?
    nonisolated(unsafe) static var root = ExtensionSources.directory

    private struct FoldersKey: Equatable {
        var root: URL
        var statusesDate: Date?
        var findRaycastScripts: Bool
        var extensionFolders: [String]
        var hiddenExtensionFolders: [String]
        var found: [String]
        var sources: [ExtensionSource]

        static func == (a: FoldersKey, b: FoldersKey) -> Bool {
            a.root == b.root && a.statusesDate == b.statusesDate && a.findRaycastScripts == b.findRaycastScripts
                && a.extensionFolders == b.extensionFolders && a.hiddenExtensionFolders == b.hiddenExtensionFolders
                && a.found == b.found
                && a.sources.elementsEqual(b.sources) { $0.url == $1.url && ($0.path ?? "") == ($1.path ?? "") }
        }
    }

    static func folders(_ config: Config, found: [String], recheck: Bool = false) -> [ExtensionStore.Folder] {
        let statuses = statuses(root)
        let key = FoldersKey(
            root: root, statusesDate: cachedStatuses?.date, findRaycastScripts: config.findRaycastScripts,
            extensionFolders: config.extensionFolders, hiddenExtensionFolders: config.hiddenExtensionFolders,
            found: found, sources: config.extensionSources)
        if !recheck, let cachedFolders, cachedFolders.key == key { return cachedFolders.folders }
        let folders = ExtensionSources.loadFolders(config, found: found, statuses: statuses, root: root)
        cachedFolders = (key, folders)
        return folders
    }

    private static func statuses(_ root: URL) -> [String: ExtensionSourceStatus] {
        let file = root.appendingPathComponent(ExtensionSources.statusFileName)
        let date = FileDate.own(file.path)
        if let cachedStatuses, cachedStatuses.url == file, cachedStatuses.date == date { return cachedStatuses.statuses }
        let statuses = ExtensionSourceStatus.load(from: file)
        cachedStatuses = (file, date, statuses)
        return statuses
    }
}

enum ExtensionSourceText {
    static func unsigned(_ url: String) -> String {
        tr("这个来源没有签名：会运行来自 \(url) 的程序", "This source isn't signed: it will run programs from \(url).")
    }

    static func gitHint(_ url: String) -> String {
        tr(
            "这里用的是你自己的 git 和 SSH 设置；先在终端里确认 git ls-remote \(url) 能用。",
            "This uses your own git and SSH setup; check that git ls-remote \(url) works in Terminal.")
    }

    static var trustUpdates: String { tr("信任它的更新", "Trust its updates") }
    static func trustUpdates(of source: ExtensionSource) -> String {
        tr("信任它的更新：\(source.repositoryName)", "Trust its updates: \(source.repositoryName)")
    }
    static var trustUpdatesHelp: String {
        tr(
            "更新以后，它的扩展给的建议照常运行；只对你信任的来源打开，比如你团队的仓库。",
            "Its extensions' suggestions keep running after its updates; turn on only for a source you trust, such as your team's repository."
        )
    }

    static func updates(_ count: Int) -> String {
        count == 1 ? tr("有 1 个更新", "1 update") : tr("有 \(count) 个更新", "\(count) updates")
    }

    static func commit(_ sha: String?, _ date: Date?, now: Date = Date()) -> String {
        [sha.map { String($0.prefix(7)) }, date.map { RelativeTime.ago($0, now: now, language: UIText.language, style: .short) }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func describe(_ error: Error) -> String {
        guard let error = error as? ExtensionSourceError else { return error.localizedDescription }
        switch error {
        case let .invalidURL(url):
            return tr(
                "不是 Git 地址（ssh://、git@主机:、https:// 或 file://）：\(url)", "Not a Git address (ssh://, git@host:, https:// or file://): \(url)")
        case .notHTTPS: return tr("不用明文的 http://：请用 https:// 或 ssh。", "Plain http:// isn't used: use https:// or ssh.")
        case .gitNotInstalled:
            return tr(
                "git 需要命令行开发工具：在终端里运行 xcode-select --install。", "git needs the Command Line Tools: run xcode-select --install in Terminal.")
        case let .git(message): return message
        case let .timedOut(seconds): return tr("git 在 \(Int(seconds)) 秒内没有完成。", "git didn't finish within \(Int(seconds)) seconds.")
        case let .noBundle(path):
            return path.map { tr("\($0) 里没有 extension.json。", "\($0) has no extension.json.") }
                ?? tr("这个仓库里没有 extension.json。", "The repository has no extension.json.")
        case .severalBundles: return tr("有好几个扩展包，选一个。", "There are several bundles: pick one.")
        case .alreadyAdded: return tr("这个来源已经加过了。", "This source is already added.")
        case .notAdded: return tr("没有这个来源。", "No such source is added.")
        case .notTrusted: return tr("还没有检查并启用。", "Not reviewed and enabled yet.")
        case .notFastForward:
            return tr(
                "仓库的历史变了（强制推送），不能直接更新：重新克隆，并重新检查一遍。",
                "The repository's history changed (a force push), so it can't simply update: re-clone it and review it again.")
        case let .invalidRef(ref): return tr("不是有效的分支、标签或提交名：\(ref)", "Not a valid branch, tag or commit name: \(ref)")
        case .credentialsInURL:
            return tr(
                "地址里不要写用户名、密码或令牌：交给 git 的凭据助手保存（git help credential）。",
                "Don't put a user name, password or token in the address: let git's credential helper keep them (git help credential).")
        case let .outsideClone(path): return tr("\(path) 指向仓库外面。", "\(path) leads out of the repository.")
        case let .folderTaken(folder, other):
            return tr(
                "它的文件夹 \(folder) 已经是另一个来源（\(other)）的了：先移除那个来源。",
                "Its folder, \(folder), is already another source's (\(other)): remove that source first.")
        }
    }
}
