import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

/// What `@open` lists on the key that changed its text (`InstantFiles`), over an app index of stand-in bundles, and the
/// name search Spotlight answers in this process (`Spotlight.names`): its steps with scripted answers
/// (`Spotlight.answers`), and once against this Mac's Spotlight, checked against what mdfind finds.
struct InstantFilesTests {
    let root: URL

    init() throws {
        root = TestScratch.temporary("InstantFilesTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func app(_ name: String, names: [String: String] = [:]) throws {
        let contents = root.appendingPathComponent("\(name).app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleName": name], format: .binary, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        guard !names.isEmpty else { return }
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("Resources"), withIntermediateDirectories: true)
        let table = names.mapValues { ["CFBundleDisplayName": $0] }
        try PropertyListSerialization.data(fromPropertyList: table, format: .binary, options: 0)
            .write(to: contents.appendingPathComponent("Resources/InfoPlist.loctable"))
    }

    /// The stand-in apps, kept: Calculator (计算器), Calendar, WeChat (微信).
    func kept(history: OpenHistory = OpenHistory(), recheck: TimeInterval = 30) throws -> InstantFiles {
        try app("Calculator", names: ["zh_CN": "计算器"])
        try app("Calendar")
        try app("WeChat", names: ["zh_CN": "微信"])
        let files = InstantFiles(index: AppIndex(folders: [root.path], apps: [], home: nil, recheckInterval: 0), recheckInterval: recheck)
        files.make(history: history)
        return files
    }

    @Test func nothingIsListedBeforeWhatIsKeptIsMade() {
        defer { try? FileManager.default.removeItem(at: root) }
        let files = InstantFiles(index: AppIndex(folders: [root.path], apps: [], home: nil))
        #expect(files.results("cal", history: OpenHistory(), now: Date()).isEmpty)
    }

    @Test func theAppsOfTheIndexByEveryNameRankedAsTheFullSearchRanksThem() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try kept()
        #expect(files.results("cal", history: OpenHistory()).map(\.name) == ["Calendar", "Calculator"], "the shorter name first")
        #expect(files.results("计算", history: OpenHistory()).map(\.path) == [root.path + "/Calculator.app"])
        let wechat = files.results("微信", history: OpenHistory())
        #expect(wechat.map(\.name) == ["WeChat"] && wechat.first?.chineseName == "微信" && wechat.first?.isFolder == false)
        // The first letter: every app it is in.
        #expect(Set(files.results("c", history: OpenHistory()).map(\.name)) == ["Calendar", "Calculator", "WeChat"])
        #expect(files.results("cal", history: OpenHistory(), limit: 1).count == 1)
        #expect(files.results("zzz", history: OpenHistory()).isEmpty)
    }

    @Test func whatWasOpenedBeforeComesFirstWhenItsNameMatches() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // Outside the index, and a path `@open` lists from (`FileSearch.isCandidate`); one that is gone isn't listed.
        let opened = "/System/Applications/Calculator.app", gone = "/Applications/No Such Calculator.app"
        var history = OpenHistory()
        history.record(gone)
        history.record(opened)
        let files = try kept(history: history)
        let rows = files.results("calc", history: history)
        #expect(rows.map(\.path) == [opened, root.path + "/Calculator.app"], "\(rows.map(\.path))")
        #expect(rows.first?.name == FileManager.default.displayName(atPath: opened))
        #expect(!files.results("wechat", history: history).contains { $0.path == opened })
    }

    @Test func aPathListsItsFolderAndAWebAddressComesFirst() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try kept()
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Calls"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("calendar.ics"))
        #expect(files.results(root.path + "/Cal", history: OpenHistory()).isEmpty, "nothing read on the key")
        let read = files.list(root.path + "/Cal", limit: 8)
        let listed = files.results(root.path + "/Cal", history: OpenHistory())
        #expect(listed.map(\.name) == ["Calls", "Calculator", "Calendar", "calendar.ics"] && listed.first?.isFolder == true,
                "folders first, an app isn't one (\(listed.map(\.name)))")
        #expect(listed == read && listed == FileSearch.complete(root.path + "/Cal", limit: 8))
        #expect(files.results("https://example.com/cal", history: OpenHistory()).map(\.path) == ["https://example.com/cal"])
        #expect(files.results("example.com", history: OpenHistory()).first?.path == SearchResult.web("example.com")?.path)
    }

    /// A path on the key (`instantResults`): nothing read from the disk then. Its folder is read off the key's thread, by
    /// the search (`list`, as `FileSearch.names` and `run` read it), and kept a moment: the keys after narrow it at once
    /// ("~/Doc" from "~/D"'s), without reading it again; another folder, or one listed too long ago, shows nothing.
    @Test func aPathTouchesNoDiskOnTheKeysThread() {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.path + "/home"
        let entries = ["Desktop", "Documents", "Downloads", "Library"].map { SearchResult(name: $0, path: folder + "/" + $0, isFolder: true) }
        let reads = Locked<[(query: String, onKeysThread: Bool)]>(initialState: [])
        let keysThread = pthread_mach_thread_np(pthread_self())
        let files = InstantFiles(index: AppIndex(folders: [], apps: [], home: nil)) { query, limit in
            reads.withLock { $0.append((query, pthread_mach_thread_np(pthread_self()) == keysThread)) }
            let prefix = query.hasSuffix("/") ? "" : (query as NSString).lastPathComponent.lowercased()
            return Array(entries.filter { $0.name.lowercased().hasPrefix(prefix) }.prefix(limit))
        }
        let now = Date()
        #expect(files.results(folder + "/", history: OpenHistory(), now: now).isEmpty)
        #expect(files.results(folder + "/D", history: OpenHistory(), now: now).isEmpty)
        #expect(reads.withLock { $0 }.isEmpty, "the key reads nothing")
        // The search reads it, off the key's thread.
        let listed = Locked<[SearchResult]>(initialState: [])
        let done = DispatchSemaphore(value: 0)
        Thread {
            listed.withLock { $0 = files.list(folder + "/", limit: 8, now: now) }
            done.signal()
        }.start()
        done.wait()
        #expect(listed.withLock { $0 } == entries)
        #expect(reads.withLock { $0.map(\.onKeysThread) } == [false])
        #expect(files.results(folder + "/", history: OpenHistory(), now: now.addingTimeInterval(1)) == entries)
        #expect(files.results(folder + "/do", history: OpenHistory(), now: now.addingTimeInterval(2)).map(\.name) == ["Documents", "Downloads"])
        #expect(files.results(folder + "/Doc", history: OpenHistory(), limit: 1, now: now.addingTimeInterval(2)).map(\.name) == ["Documents"])
        #expect(files.results(root.path + "/other/", history: OpenHistory(), now: now.addingTimeInterval(2)).isEmpty, "another folder")
        #expect(files.results(folder + "/D", history: OpenHistory(), now: now.addingTimeInterval(InstantFiles.listingKept + 1)).isEmpty,
                "listed too long ago")
        #expect(reads.withLock { $0.count } == 1, "read once, by the search")
        // "~/D" listed: "~/" isn't known from it (the other names weren't read).
        _ = files.list(folder + "/D", limit: 8, now: now)
        #expect(files.results(folder + "/", history: OpenHistory(), now: now).isEmpty)
        #expect(files.results(folder + "/Dow", history: OpenHistory(), now: now).map(\.name) == ["Downloads"])
    }

    /// One @'s search for a path (`FileSearch.names`, `SessionServices.searchFileNames`) lists its folder, off the key's
    /// thread, and the app's `instantResults` shows it at once on the next key.
    @Test func oneAtsSearchListsAPathsFolder() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.path + "/listed"
        for name in ["alpha", "beta"] { try FileManager.default.createDirectory(atPath: folder + "/" + name, withIntermediateDirectories: true) }
        try Data().write(to: URL(fileURLWithPath: folder + "/notes.txt"))
        #expect(InstantFiles.shared.results(folder + "/", history: OpenHistory()).isEmpty)
        // The next key as of when the search started: the folder is listed after that. (Under the load of the whole run
        // this test may go on seconds after the search was done, past the moment its listing is kept.)
        let started = Date()
        let found = await FileSearch.names(folder + "/", history: OpenHistory())
        #expect(found.map(\.name) == ["alpha", "beta", "notes.txt"], "\(found.map(\.name))")
        #expect(InstantFiles.shared.results(folder + "/b", history: OpenHistory(), now: started).map(\.name) == ["beta"])
    }

    @Test func whatIsKeptIsMadeAgainOnceOutOfDateOrForAPathOpenedSince() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try kept()
        let made = Date()
        try app("Calligraphy")
        // Within the interval nothing is made again: the new app isn't listed yet.
        #expect(!files.results("calli", history: OpenHistory(), now: made.addingTimeInterval(10)).contains { $0.name == "Calligraphy" })
        // Past it: made again off this thread, then listed.
        _ = files.results("calli", history: OpenHistory(), now: made.addingTimeInterval(31))
        #expect(await Timing.eventually { files.results("calli", history: OpenHistory()).map(\.name) == ["Calligraphy"] })
        // A path opened since: made again at once.
        var history = OpenHistory()
        history.record("/System/Applications/Calculator.app")
        _ = files.results("calc", history: history)
        #expect(await Timing.eventually { files.results("calc", history: history).first?.path == "/System/Applications/Calculator.app" })
    }

    /// `root` as the system's list of what is mounted would have it: without links (the temporary folder is in /var, a
    /// link to /private/var).
    var real: String {
        guard let real = realpath(root.path, nil) else { return root.path }
        defer { free(real) }
        return String(cString: real)
    }

    /// A server's volume (a stand-in: `root`/share, mounted from a server as `mounts` has it), and links to it and to
    /// a folder here, in `root`.
    func server() throws -> (share: String, mounts: Mounts) {
        let share = real + "/share"
        try FileManager.default.createDirectory(atPath: share + "/sub", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: root.path + "/here", withIntermediateDirectories: true)
        for (link, target) in [("NAS", share), ("relative", "share/sub"), ("chain", root.path + "/NAS"), ("near", "here"), ("loop", "loop")] {
            try FileManager.default.createSymbolicLink(atPath: root.path + "/" + link, withDestinationPath: target)
        }
        return (share, Mounts(points: [("/", true), ("/System/Volumes/Data", true), (share, false)]))
    }

    @Test func onlyAFolderOfThisMacIsReadAtOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(Mounts().isLocal("/") && Mounts().isLocal(root.path) && Mounts().isLocal("/System/Applications"))
        let (share, mounts) = try server()
        // On the server's volume however it is written, or through a link (`~/NAS` → `/Volumes/share`).
        for path in [share, share + "/sub", root.path + "/SHARE/sub", root.path + "/./share", root.path + "//share/sub",
                     root.path + "/here/../share", root.path + "/NAS", root.path + "/NAS/sub", root.path + "/relative",
                     root.path + "/chain/sub", root.path + "/loop"] {
            #expect(!mounts.isLocal(path), "\(path)")
        }
        for path in ["/", root.path, root.path + "/here", root.path + "/near", root.path + "/near/../here", root.path + "/no/such/folder"] {
            #expect(mounts.isLocal(path), "\(path)")
        }
        #expect(!mounts.isLocalVolume(share.uppercased()) && mounts.isLocalVolume(root.path + "/NAS"), "the path as written")
        // The system's own list: what it says of the server's volume as a stand-in is true of this Mac's.
        #expect(Mounts().isLocal(root.path + "/NAS/sub"))
    }

    @Test func aFolderIsListedByFileNameAndOnlyWhatIsShownIsNamed() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (share, server) = try server()
        let list = root.path + "/list"
        // A folder; a server's volume mounted here (Finder would name it "Backup"); links to the server and to a folder
        // here; an app; files.
        let backup = real + "/list/Backup.localized"
        for folder in ["b-folder", "Backup.localized", "Tool.app"] {
            try FileManager.default.createDirectory(atPath: list + "/" + folder, withIntermediateDirectories: true)
        }
        try FileManager.default.createSymbolicLink(atPath: list + "/NAS", withDestinationPath: share)
        try FileManager.default.createSymbolicLink(atPath: list + "/Near", withDestinationPath: "../here")
        for file in ["c.txt", "A.txt", ".hidden"] { try Data().write(to: URL(fileURLWithPath: list + "/" + file)) }
        let mounts = Mounts(points: server.points + [(backup, false)])
        let listed = FileSearch.complete(list + "/", limit: 8, mounts: mounts)
        #expect(listed.map(\.name) == ["b-folder", "Backup.localized", "Near", "A.txt", "c.txt", "NAS", "Tool"], "\(listed.map(\.name))")
        #expect(listed.map(\.isFolder) == [true, true, true, false, false, false, false], "a link to the server isn't followed")
        #expect(FileSearch.complete(list + "/", limit: 2, mounts: mounts).map(\.name) == ["b-folder", "Backup.localized"])
        #expect(FileSearch.complete(list + "/n", limit: 8, mounts: mounts).map(\.name) == ["Near", "NAS"])
        // On this Mac all of them: the volume is named as Finder names it, and the link is followed.
        let here = FileSearch.complete(list + "/", limit: 8)
        #expect(here.map(\.name) == ["b-folder", "Backup", "NAS", "Near", "A.txt", "c.txt", "Tool"], "\(here.map(\.name))")
        // A folder on the server is read only by the search, off the key's thread: as before, links followed.
        #expect(FileSearch.complete(root.path + "/", limit: 10, mounts: server).first { $0.name == "near" }?.isFolder == true)
        #expect(FileSearch.complete(share + "/", limit: 8, mounts: server).map(\.name) == ["sub"])
    }

    @Test func aLargeFolderIsListedAtOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // A Downloads folder of 3,000 files and 100 folders: `complete` names only the 8 it lists.
        let big = root.path + "/big"
        for index in 0..<100 { try FileManager.default.createDirectory(atPath: big + "/folder \(index)", withIntermediateDirectories: true) }
        for index in 0..<3000 { FileManager.default.createFile(atPath: big + "/file \(index).pdf", contents: nil) }
        _ = FileManager.default.displayName(atPath: big)
        var listed: [SearchResult] = []
        let time = Timing.cpuSeconds { listed = FileSearch.complete(big + "/", limit: 8) }.seconds
        #expect(listed.map(\.name) == ["folder 0", "folder 1", "folder 10", "folder 11", "folder 12", "folder 13", "folder 14", "folder 15"],
                "\(listed.map(\.name))")
        // Naming them all took 0.15 s of CPU on a Mac mini (a debug build), this 2.3 ms.
        #expect(time < 0.05, "\(time) s")
        #expect(FileSearch.complete(big + "/file 29", limit: 8).map(\.name) == ["file 29.pdf", "file 290.pdf"] + (2900...2905).map { "file \($0).pdf" })
    }

    @Test func theFullSearchFindsWhatWasOpenedByItsName() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var history = OpenHistory()
        history.record("/System/Applications/Calculator.app")
        history.record("/Applications/No Such Calculator.app")
        let found = FileSearch.openedFiles(history, keywords: ["calc"], places: [], apps: [:])
        #expect(found.map(\.path) == ["/System/Applications/Calculator.app"], "only what is still there")
        #expect(FileSearch.openedFiles(history, keywords: ["applications"], places: [], apps: [:]).isEmpty, "a folder isn't its name")
        let indexed = ["/System/Applications/Calculator.app": AppIndex.App(path: "/System/Applications/Calculator.app", names: [])]
        #expect(FileSearch.openedFiles(history, keywords: ["calc"], places: [], apps: indexed).isEmpty, "an app of the index by its names only")
        // What is on a server isn't looked for: it counts as gone.
        let (share, mounts) = try server()
        try Data().write(to: URL(fileURLWithPath: share + "/sub/calculations.numbers"))
        history.record(share + "/sub/calculations.numbers")
        #expect(FileSearch.openedFiles(history, keywords: ["calc"], places: [], apps: [:]).count == 2)
        #expect(FileSearch.openedFiles(history, keywords: ["calc"], places: [], apps: [:], mounts: mounts).map(\.path)
            == ["/System/Applications/Calculator.app"])
        #expect(FileSearch.isThere(share + "/sub", mounts: Mounts()) && !FileSearch.isThere(share + "/sub", mounts: mounts))
    }

    // MARK: - Spotlight's names

    /// A query of this Mac's Spotlight that went unanswered.
    struct Unanswered: Error, CustomStringConvertible {
        let keyword: String, seconds: Double
        var description: String { "Spotlight didn't answer \(keyword) in \(seconds) s" }
    }

    /// What `names` finds for `keyword` in `scopes` (`within` days), on a thread of its own. It answers on dispatch's
    /// threads, which the tests that wait for a child process may all take for seconds (`SpotlightTests.inBackground`):
    /// it is given a minute, and not answering by then is a failure (`Unanswered`), which ends the test there: a
    /// Spotlight held up by another query answers none of the next ones for minutes.
    func names(_ keyword: String, in scopes: [String] = ["/System/Applications"], within days: Int? = nil) async throws -> [FileSearchRanking.Found] {
        let seconds = 60.0, started = Date()
        let found = await withCheckedContinuation { continuation in
            Thread { continuation.resume(returning: Spotlight(until: .now() + seconds).names(keyword, in: scopes, within: days)) }
                .start()
        }
        if Date().timeIntervalSince(started) >= seconds { throw Unanswered(keyword: keyword, seconds: seconds) }
        return found ?? []
    }

    /// `body` on a thread of its own (it blocks), awaited.
    func inBackground<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in Thread { continuation.resume(returning: body()) }.start() }
    }

    /// Whether this Mac's Spotlight answers now, as mdfind asks it in a process of its own: Calculator found in
    /// /System/Applications, and what `keyword` names in each of `scopes` counted, within `seconds`.
    static func spotlightAnswers(_ keyword: String, in scopes: [String], within seconds: Double = 30) -> Bool {
        let searches = [["-count", "-onlyin", "/System/Applications", "-name", "Calculator"]]
            + scopes.map { ["-count", "-onlyin", $0, "-name", keyword] }
        let counts = (Spotlight(until: .now() + seconds).mdfind(each: searches) ?? [])
            .map { Int(String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
        return counts.count == searches.count && !counts.contains(nil) && (counts[0] ?? 0) > 0
    }

    /// Whether this Mac's Spotlight answers soon (`spotlightAnswers` within 5 s, as mdfind asks it, not as `names` does:
    /// a probe through `names` would skip the test that should fail when `names` is broken). A query of a large home
    /// folder held it for minutes on the Mac mini, and every other query with it, mdfind's too.
    static func spotlightAnswersSoon() async -> Bool {
        await withCheckedContinuation { continuation in
            Thread { continuation.resume(returning: spotlightAnswers("Calculator", in: [], within: 5)) }.start()
        }
    }

    /// `body`, which asks this Mac's Spotlight: what it records is a failure while Spotlight answers mdfind
    /// (`spotlightAnswers` for `keyword` in `scopes`, asked at the first issue), else a known issue, as the on-screen
    /// tests are skipped while the screen is locked. The Mac mini's Spotlight stops answering for minutes when its disk is
    /// nearly full ("the system urgently needs disk space" was logged during the CI runs these failed in, and an earlier
    /// run of this suite alone then failed too) or its load is far past its cores: a query never ends ("Spotlight didn't
    /// answer … in 60 s"), or ends at once with nothing (a search over before its cancel: "names == nil"). What these
    /// tests check of `Spotlight` can't be told then.
    func againstSpotlight(_ keyword: String = "calc", in scopes: [String] = [], _ body: () async throws -> Void) async rethrows {
        let answers = Locked<Bool?>(initialState: nil)
        try await withKnownIssue("this Mac's Spotlight doesn't answer mdfind either", isIntermittent: true) {
            try await body()
        } matching: { _ in
            answers.withLock { known in
                if known == nil { known = Self.spotlightAnswers(keyword, in: scopes) }
                return known == false
            }
        }
    }

    /// What `mdfind -name keyword -onlyin folder` prints, the paths: what it printed within a minute (`Spotlight.mdfind`
    /// stops it then), not what it would print after a Spotlight held up for minutes.
    func mdfind(_ keyword: String, in folder: String) async -> Set<String> {
        let printed = await inBackground { Spotlight(until: .now() + 60).mdfind(["-onlyin", folder, "-name", keyword]) ?? Data() }
        return Set(String(decoding: printed, as: UTF8.self).split(separator: "\n").map(String.init))
    }

    /// The one test that asks this Mac's Spotlight what it finds (`names`, the query in this process): what mdfind finds,
    /// with the dates Spotlight keeps, and what a query of the recent ones (`within`) means to it. Run only while
    /// Spotlight answers (`spotlightAnswersSoon`), else skipped, saying so; one that stops answering midway (held up by
    /// another program's query) is a known issue while mdfind gets no answer either (`againstSpotlight`). Only small
    /// folders are asked, which it answers at once: /System/Applications, and this test's own folder for files with
    /// dates (the checkout, in the home folder as a rule, and indexed there), not the whole home folder, which held
    /// Spotlight for minutes on the Mac mini.
    @Test(.enabled("this Mac's Spotlight didn't find Calculator in /System/Applications within 5 s (mdfind)") {
        await InstantFilesTests.spotlightAnswersSoon()
    })
    func namesAreFoundAsMdfindFindsThemWithTheirDates() async throws {
        try await againstSpotlight {
            for keyword in ["calc", "Ca", "system"] {
                let found = try await names(keyword)
                let printed = await mdfind(keyword, in: "/System/Applications")
                #expect(Set(found.map(\.path)) == printed, "\(keyword): \(found.map(\.path))")
            }
            // The dates Spotlight keeps.
            for found in try await names("calc") {
                let item = try #require(NSMetadataItem(url: URL(fileURLWithPath: found.path)))
                #expect(found.lastUsed == item.value(forAttribute: "kMDItemLastUsedDate") as? Date, "\(found.path)")
                #expect(found.modified == item.value(forAttribute: "kMDItemContentModificationDate") as? Date, "\(found.path)")
            }
            // A recent query finds every app, however long ago it was used.
            let apps = Set(try await names("a").map(\.path).filter { $0.hasSuffix(".app") })
            let today = Set(try await names("a", within: 0).map(\.path))
            #expect(!apps.isEmpty && today.isSuperset(of: apps))
            // And each file used or changed in the last 29 days, before the test started (what changes while it runs may
            // be found by one query and not the other). All of them asked first: a file Spotlight takes in between is
            // then in the recent ones only, never in all of them only.
            let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
            let started = Date()
            let all = try await names("a", in: [folder])
            // Nothing found here would check nothing: a failure, a known issue only when mdfind finds nothing here
            // either (this checkout isn't in Spotlight's index: a folder kept out of it, a volume it doesn't index).
            var unindexed = false
            if all.isEmpty { unindexed = await mdfind("a", in: folder).isEmpty }
            withKnownIssue("Spotlight doesn't index this checkout: mdfind finds nothing in it either") {
                #expect(!all.isEmpty, "no file named \"a…\" found in \(folder): no dates checked")
            } when: { unindexed }
            let recent = Set(try await names("a", in: [folder], within: 30).map(\.path))
            let lately = all.filter { file in
                file.latest.map { $0 > started.addingTimeInterval(-29 * 86_400) && $0 < started.addingTimeInterval(-60) } ?? false
            }
            #expect(lately.allSatisfy { recent.contains($0.path) || !FileManager.default.fileExists(atPath: $0.path) },
                    "\(lately.map(\.path).filter { !recent.contains($0) })")
            #expect(recent.count <= all.count + 10)
        }
    }

    // MARK: - Spotlight's names, scripted

    /// A query of `names` (`Spotlight.answers`): the keyword, the scopes and the days asked for.
    struct Asked: Equatable, Sendable, CustomStringConvertible {
        var keyword: String, scopes: [String], days: Int?
        var description: String { "\(keyword) within \(days.map { "\($0) days" } ?? "all time") in \(scopes)" }
    }

    /// A Spotlight that asks no index (`Spotlight.answers`): each query of `names` is answered by `answer` (what it found;
    /// nil: stopped, nothing of it kept) and recorded in `asked`, in the order asked.
    static func scripted(until deadline: DispatchTime = .now() + 60,
                         _ answer: @escaping @Sendable (Asked) -> [FileSearchRanking.Found]?) -> (spotlight: Spotlight, asked: Locked<[Asked]>) {
        let spotlight = Spotlight(until: deadline), asked = Locked<[Asked]>(initialState: [])
        spotlight.answers = { keyword, scopes, days in
            let query = Asked(keyword: keyword, scopes: scopes, days: days)
            asked.withLock { $0.append(query) }
            return answer(query)
        }
        return (spotlight, asked)
    }

    /// The steps of a name search (`names(each:recentFirst:enough:)`) over a scripted Spotlight, which answers as one
    /// would of the apps in /System/Applications: "a" names one used since yesterday, two used in the last 30 days (that
    /// one among them), four in all; "b" one, not lately. Each step is asked only while what was found so far isn't
    /// enough, and none after it is.
    @Test func aNameSearchAsksForMoreOnlyWhileWhatItFoundIsntEnough() async {
        let scopes = ["/System/Applications"]
        func apps(_ names: String...) -> [FileSearchRanking.Found] { names.map { FileSearchRanking.Found(path: "/System/Applications/\($0).app") } }
        let yesterday = apps("App Store"), month = apps("App Store", "Automator")
        let all = apps("App Store", "Automator", "Utilities/Activity Monitor", "Utilities/AirPort Utility"), b = apps("Books")
        let index: [String: [Int?: [FileSearchRanking.Found]]] = ["a": [1: yesterday, 30: month, nil: all], "b": [nil: b]]
        let answer: @Sendable (Asked) -> [FileSearchRanking.Found]? = { index[$0.keyword]?[$0.days] ?? [] }
        func paths(_ found: [FileSearchRanking.Found]...) -> [String] { found.flatMap { $0.map(\.path) } }
        func a(_ days: Int?) -> Asked { Asked(keyword: "a", scopes: scopes, days: days) }
        /// What "a" found, from yesterday on (`recent`), while `enough` says it isn't; what `enough` was told (the
        /// counts); the queries asked.
        func search(recent: [Int] = [1, 30], enough: @escaping @Sendable (_ told: Int, _ found: Int) -> Bool)
            async -> (found: [[String]]?, told: [Int], asked: [Asked]) {
            let told = Locked(initialState: [Int]())
            let (spotlight, asked) = Self.scripted(answer)
            let found = await inBackground {
                spotlight.names(each: ["a"], in: scopes, recentFirst: recent, enough: { found in
                    enough(told.withLock { $0.append(found.count); return $0.count }, found.count)
                })?.map { $0.map(\.path) }
            }
            return (found, told.withLock { $0 }, asked.withLock { $0 })
        }
        /// "a" asked up to `steps` times.
        func each(_ steps: Int, recent: [Int] = [1, 30]) async -> (found: [[String]]?, told: [Int], asked: [Asked]) {
            await search(recent: recent) { told, _ in told >= steps }
        }
        let (y, m, n) = (yesterday.count, yesterday.count + month.count, yesterday.count + month.count + all.count)
        #expect(await each(1) == ([paths(yesterday)], [y], [a(1)]), "what was used or changed since yesterday only")
        #expect(await each(2) == ([paths(yesterday, month)], [y, m], [a(1), a(30)]))
        #expect(await each(3) == ([paths(yesterday, month, all)], [y, m, n], [a(1), a(30), a(nil)]), "everything")
        #expect(await each(5) == ([paths(yesterday, month, all)], [y, m, n], [a(1), a(30), a(nil)]), "nothing more")
        #expect(await each(5, recent: []) == ([paths(all)], [all.count], [a(nil)]), "all at once")
        // Enough as what was found says (as `@open`'s `fillsRows` does): the step that makes it enough is the last.
        func untilFound(_ wanted: Int) async -> (found: [[String]]?, asked: [Asked]) {
            let searched = await search { _, found in found >= wanted }
            return (searched.found, searched.asked)
        }
        #expect(await untilFound(1) == ([paths(yesterday)], [a(1)]), "yesterday's are enough")
        #expect(await untilFound(3) == ([paths(yesterday, month)], [a(1), a(30)]), "the month's are enough: all aren't asked")
        #expect(await untilFound(4) == ([paths(yesterday, month, all)], [a(1), a(30), a(nil)]), "only all are enough")
        #expect(await untilFound(100) == ([paths(yesterday, month, all)], [a(1), a(30), a(nil)]), "never enough: all are the last")
        // Each keyword with its own steps, all of them asked at once.
        let (spotlight, asked) = Self.scripted(answer)
        let both = await inBackground { spotlight.names(each: ["a", "b"], in: scopes)?.map { $0.map(\.path) } }
        #expect(both == [paths(all), paths(b)])
        #expect(asked.withLock { $0 }.sorted { $0.keyword < $1.keyword } == [a(nil), Asked(keyword: "b", scopes: scopes, days: nil)])
    }

    /// A name search whose query ends with nothing (`Spotlight.answers`' nil, as a stopped query does) keeps what the
    /// keyword found before it and asks nothing more of that keyword; the others go on. One whose time runs out while
    /// it is asked keeps what was found by then (a query past the time limit returns what it found) and asks nothing
    /// more. Once cancelled it returns nothing and asks nothing more; cancelled or out of time before it starts, it asks
    /// nothing at all.
    @Test func aNameSearchAsksNothingMoreOnceAQueryIsStoppedOrTheTimeIsUpOrItIsCancelled() async {
        let scopes = ["/System/Applications"]
        let found: @Sendable (Asked) -> [FileSearchRanking.Found] = { query in
            [FileSearchRanking.Found(path: "/System/Applications/\(query.keyword) \(query.days.map(String.init) ?? "all").app")]
        }
        func asked(_ keyword: String, _ days: Int?...) -> [Asked] { days.map { Asked(keyword: keyword, scopes: scopes, days: $0) } }
        func paths(_ keyword: String, _ days: Int?...) -> [String] {
            days.flatMap { found(Asked(keyword: keyword, scopes: scopes, days: $0)) }.map(\.path)
        }
        // The month's query of "a" stopped: yesterday's kept, all of them not asked, and `enough` not told of it.
        let told = Locked(initialState: [[String]]())
        let (stopping, stopped) = Self.scripted { $0.keyword == "a" && $0.days == 30 ? nil : found($0) }
        let a = await inBackground {
            stopping.names(each: ["a"], in: scopes, recentFirst: [1, 30], enough: { found in
                told.withLock { $0.append(found.map(\.path)) }
                return false
            })?.map { $0.map(\.path) }
        }
        #expect(a == [paths("a", 1)])
        #expect(stopped.withLock { $0 } == asked("a", 1, 30), "nothing more asked of a")
        #expect(told.withLock { $0 } == [paths("a", 1)])
        // Another keyword asked alongside goes on.
        let (alongside, both) = Self.scripted { $0.keyword == "a" && $0.days == 30 ? nil : found($0) }
        let each = await inBackground {
            alongside.names(each: ["a", "b"], in: scopes, recentFirst: [1, 30], enough: { _ in false })?.map { $0.map(\.path) }
        }
        #expect(each == [paths("a", 1), paths("b", 1, 30, nil)])
        #expect(both.withLock { $0 }.filter { $0.keyword == "b" } == asked("b", 1, 30, nil))
        #expect(both.withLock { $0 }.filter { $0.keyword == "a" } == asked("a", 1, 30))
        // The time limit passes while yesterday's is asked (the Spotlight made on the thread that asks, so that none of
        // its time goes before the first query).
        let late = await inBackground { () -> (found: [[String]]?, asked: [Asked]) in
            let deadline = DispatchTime.now() + 1
            let (spotlight, asked) = Self.scripted(until: deadline) { query in
                while DispatchTime.now() < deadline { usleep(10_000) }
                return found(query)
            }
            let result = spotlight.names(each: ["a"], in: scopes, recentFirst: [1, 30], enough: { _ in false })?.map { $0.map(\.path) }
            return (result, asked.withLock { $0 })
        }
        #expect(late == ([paths("a", 1)], asked("a", 1)), "what was found by the time limit, nothing asked after it")
        // Cancelled while yesterday's is asked.
        let asking = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let (cancelling, cancelAsked) = Self.scripted { query in
            asking.signal()
            _ = release.wait(timeout: .now() + 60)
            return found(query)
        }
        let search = Task { await inBackground { cancelling.names(each: ["a"], in: scopes, recentFirst: [1, 30], enough: { _ in false }) } }
        #expect(await inBackground { asking.wait(timeout: .now() + 60) == .success }, "yesterday's never asked")
        cancelling.cancel()
        for _ in 0..<3 { release.signal() }  // each step it could ask
        #expect(await search.value == nil, "nothing once cancelled")
        #expect(cancelAsked.withLock { $0 } == asked("a", 1), "nothing asked after the cancel")
        // Cancelled, or out of time, before it starts: nothing asked.
        let (cancelled, notAsked) = Self.scripted { found($0) }
        cancelled.cancel()
        #expect(cancelled.names("a", in: scopes) == nil)
        #expect(await inBackground { cancelled.names(each: ["a", "b"], in: scopes, recentFirst: [1, 30]) } == nil)
        let (spent, notAskedLate) = Self.scripted(until: .now()) { found($0) }
        #expect(spent.names("a", in: scopes) == [], "no time left")
        #expect(await inBackground { spent.names(each: ["a"], in: scopes, recentFirst: [1, 30])?.map { $0.map(\.path) } } == [[]])
        #expect(notAsked.withLock { $0 }.isEmpty && notAskedLate.withLock { $0 }.isEmpty, "asked once cancelled or out of time")
    }

    /// `@open`'s steps over a scripted Spotlight, asked as `FileSearch.search` asks them (`FileSearch.scopes`,
    /// `recentDays`, and `fillsRows` for its 8 rows): in the folders `@open` lists from, what was used or changed since
    /// yesterday first, then in the last 30 days, and all the matches only when those don't fill the rows.
    /// (`FileSearch.search` itself reads this Mac's app index, `AppIndex.shared`, which a test can't replace: its places'
    /// names took 53 s on the Mac mini.)
    @Test func openAsksForAllTheNamesOnlyWhenTheRecentOnesDontFillTheRows() async {
        let home = FileManager.default.homeDirectoryForCurrentUser.path, scopes = FileSearch.scopes()
        // Each window finds the latest notes: what was used since yesterday is among the month's, and those among all.
        let notes: @Sendable (Int) -> [FileSearchRanking.Found] = { count in
            (0..<count).map { FileSearchRanking.Found(path: home + "/Documents/notes \($0).txt") }
        }
        func paths(_ counts: Int...) -> [String] { counts.flatMap { notes($0).map(\.path) } }
        /// What "notes" found when yesterday's query finds `yesterday` and the month's `month` (all of them: 20), and the
        /// days asked.
        func search(yesterday: Int, month: Int) async -> (found: [[String]]?, days: [Int?]) {
            let (spotlight, asked) = Self.scripted { notes($0.days == 1 ? yesterday : $0.days == 30 ? month : 20) }
            let found = await inBackground {
                spotlight.names(each: ["notes"], in: scopes, recentFirst: FileSearch.recentDays, enough: { found in
                    FileSearch.fillsRows(found, limit: 8, keywords: ["notes"], places: [])
                })?.map { $0.map(\.path) }
            }
            let queries = asked.withLock { $0 }
            #expect(queries.allSatisfy { $0.keyword == "notes" && $0.scopes == scopes }, "\(queries)")
            return (found, queries.map(\.days))
        }
        #expect(await search(yesterday: 8, month: 12) == ([paths(8)], [1]), "yesterday's 8 fill the rows")
        #expect(await search(yesterday: 2, month: 9) == ([paths(2, 9)], [1, 30]), "the month's 9 fill them: all aren't asked")
        #expect(await search(yesterday: 2, month: 5) == ([paths(2, 5, 20)], [1, 30, nil]), "the month's 5 don't")
        #expect(await search(yesterday: 0, month: 0) == ([paths(20)], [1, 30, nil]), "nothing lately")
    }

    @Test func theRowsAreFilledWhenSoManyFilesAreListed() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let files = (0..<8).map { FileSearchRanking.Found(path: home + "/Documents/sales \($0).pdf") }
        #expect(FileSearch.fillsRows(files, limit: 8, keywords: ["sa"], places: []))
        #expect(!FileSearch.fillsRows(Array(files.dropLast()), limit: 8, keywords: ["sa"], places: []))
        // Only those `@open` would list: not in Library, not noise, named by every keyword.
        let unlisted = [home + "/Library/sales.pdf", home + "/Documents/build/sales.o", "/usr/share/sales.txt"].map { FileSearchRanking.Found(path: $0) }
        #expect(!FileSearch.fillsRows(Array(files.dropLast()) + unlisted, limit: 8, keywords: ["sa"], places: []))
        #expect(!FileSearch.fillsRows(files, limit: 8, keywords: ["sa", "xlsx"], places: []))
        #expect(FileSearch.fillsRows(files, limit: 8, keywords: ["sa", "pdf"], places: []))
    }

    /// `names` on a thread of its own, and when it returned there: what a test times, not when the task awaiting it is
    /// run again (in a loaded test run that waits for the concurrency pool, which tests waiting for a session hold).
    func timedNames(_ spotlight: Spotlight, _ keyword: String, in scopes: [String]) -> Task<(found: [FileSearchRanking.Found]?, at: Date), Never> {
        Task { await inBackground { (spotlight.names(keyword, in: scopes), Date()) } }
    }

    /// A query over for its waiter (cancelled, stopped, past its time) while a batch of its results is read reads
    /// nothing more of it, on its own queue: each result is read only while the query isn't over, and none of the batch
    /// is kept.
    @Test func aCancelledQueryReadsNothingMoreOfABatch() {
        let over = Locked(initialState: false)
        let asked = Locked<[CFIndex]>(initialState: [])
        let found = Spotlight.Query.results(0..<2000, isOver: { over.withLock { $0 } }) { index in
            asked.withLock { $0.append(index) }
            if index == 2 { over.withLock { $0 = true } }  // the cancel comes as the third is read
            return FileSearchRanking.Found(path: "/tmp/\(index)")
        }
        #expect(found == nil, "nothing of the batch kept")
        #expect(asked.withLock { $0 } == [0, 1, 2], "nothing read after the cancel")
        let all = Spotlight.Query.results(0..<3, isOver: { false }) { FileSearchRanking.Found(path: "/tmp/\($0)") }
        #expect(all?.map(\.path) == ["/tmp/0", "/tmp/1", "/tmp/2"])
        #expect(Spotlight.Query.results(0..<3, isOver: { true }) { _ in Issue.record("read"); return nil } == nil)
    }

    @Test func aNameSearchEndsAtOnceWhenCancelledWhileSpotlightLooks() async throws {
        try await againstSpotlight {
            // Everything in /System/Library: some 200,000 items, 4 s on the Mac mini. Not everything on the startup disk:
            // that took over 5 minutes there, and a query of it stopped at once still held Spotlight a minute after,
            // every other query waiting meanwhile (an mdfind of /System/Applications 60 s, 2026-12-17).
            let spotlight = Spotlight(until: .now() + 60)
            let found = timedNames(spotlight, "", in: ["/System/Library"])
            #expect(await Timing.eventually { spotlight.isAsking })
            try await Task.sleep(for: .milliseconds(5))
            let cancelling = Date()
            spotlight.cancel()
            let (names, returned) = await found.value
            #expect(names == nil)
            #expect(returned.timeIntervalSince(cancelling) < 1, "\(returned.timeIntervalSince(cancelling)) s")
            #expect(!spotlight.isAsking)
        }
        // Not started once cancelled.
        let cancelled = Spotlight(until: .now() + 10)
        cancelled.cancel()
        #expect(cancelled.names("a", in: ["/System/Applications"]) == nil)
        #expect(cancelled.names(each: ["a", "b"], in: ["/System/Applications"]) == nil)
    }

    /// Under load Spotlight's own deliveries back the query's queue up (a loaded test run took 12.8 s to return after a
    /// cancel): a cancel and the time limit don't wait behind them, the query is stopped once they are through, and
    /// nothing is read of a cancelled one. The queue held up here once the query runs, as that backlog does (a small
    /// query: what is held up is the queue, whatever Spotlight finds), until the test lets it go: a hold of its own time
    /// (3 s) may run out before the cancel on a loaded Mac (a task's turn there has waited 15 s: the Makefile's
    /// TEST_THREADS), and Spotlight then answers first. A wait for the queue is one for the hold (`Timing.longSleep` at
    /// most), so what is timed is bound well before it.
    @Test func aCancelOrTheTimeLimitDoesntWaitForTheQueryToComeToIt() async throws {
        try await againstSpotlight {
            let scopes = ["/System/Applications"]
            let asked = Locked<[Spotlight.Query]>(initialState: [])
            let release = DispatchSemaphore(value: 0), released = Locked(initialState: false)
            // Each held queue let go, once: before the last check, or as the test ends early.
            let letGo: @Sendable () -> Void = {
                guard !released.withLock({ was in defer { was = true }; return was }) else { return }
                for _ in asked.withLock({ $0 }) { release.signal() }
            }
            defer { letGo() }
            let hold: @Sendable (Spotlight.Query) -> Void = { query in
                asked.withLock { $0.append(query) }
                query.queue.async { _ = release.wait(timeout: .now() + .seconds(Timing.longSleep)) }
            }
            let spotlight = Spotlight(until: .now() + 60)
            spotlight.queryRuns = hold
            let found = timedNames(spotlight, "", in: scopes)
            #expect(await Timing.eventually { !asked.withLock { $0 }.isEmpty })
            try await Task.sleep(for: .milliseconds(100))
            let cancelling = Date()
            spotlight.cancel()
            let (names, returned) = await found.value
            #expect(names == nil)
            #expect(returned.timeIntervalSince(cancelling) < Timing.wellBeforeLongSleep, "\(returned.timeIntervalSince(cancelling)) s")
            let limited = Spotlight(until: .now() + 0.3)
            limited.queryRuns = hold
            let started = Date()
            let (some, ended) = await timedNames(limited, "", in: scopes).value
            #expect(some != nil && ended.timeIntervalSince(started) < Timing.wellBeforeLongSleep, "\(ended.timeIntervalSince(started)) s")
            // Once the queue comes to them: nothing was read of the cancelled one.
            let cancelled = try #require(asked.withLock { $0 }.first)
            letGo()
            #expect(await inBackground { cancelled.queue.sync { cancelled.read } } == 0)
        }
    }

    @Test func aNameSearchEndsAtTheTimeLimitWithWhatItFound() async {
        // What was found by then is kept, not dropped as when cancelled. All of /System/Library takes Spotlight some 4 s
        // on the Mac mini (alone, this returns after 0.5 s; not the whole startup disk, which held Spotlight long after:
        // `aNameSearchEndsAtOnceWhenCancelledWhileSpotlightLooks`), and a loaded test run has held its answers for 25 s:
        // the bound is for a query that never ends.
        let started = Date()
        let found = await inBackground { Spotlight(until: .now() + 0.5).names("", in: ["/System/Library"]) }
        #expect(found != nil)
        #expect(Date().timeIntervalSince(started) < 50, "\(Date().timeIntervalSince(started)) s")
        #expect(await inBackground { Spotlight(until: .now()).names("calc", in: ["/System/Applications"]) } == [], "no time left")
    }

    @Test func namesAreLookedForInWhatIsRecentFirstAndOnlyWhereOpenLooks() {
        #expect(FileSearch.recentDays == [1, 30])
        let scopes = FileSearch.scopes()
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(Array(scopes.prefix(3)) == [home, "/Applications", "/System/Applications"])
        #expect(scopes.dropFirst(3).allSatisfy { $0.hasPrefix("/Volumes/") && !$0.hasPrefix("/Volumes/.") }, "\(scopes)")
        #expect(scopes.allSatisfy { FileSearch.isCandidate($0 + "/x") }, "only where `isCandidate` lists files from")
        // The startup disk's link in /Volumes leads to "/": Spotlight would look everywhere.
        #expect(!scopes.contains { (try? FileManager.default.destinationOfSymbolicLink(atPath: $0)) != nil })
        // A server's volume isn't searched.
        let volumes = ((try? FileManager.default.contentsOfDirectory(atPath: "/Volumes")) ?? []).map { ("/Volumes/" + $0, false) }
        #expect(FileSearch.scopes(mounts: Mounts(points: [("/", true)] + volumes)) == Array(scopes.prefix(3)))
    }
}
