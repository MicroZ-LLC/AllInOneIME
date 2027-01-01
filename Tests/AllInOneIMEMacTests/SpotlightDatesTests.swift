import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

struct SpotlightDatesTests {
    final class Stuck: @unchecked Sendable {
        let gate = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var asked = 0
        var count: Int { lock.withLock { asked } }
        func lookup(_ path: String) -> SpotlightDates.Dates? {
            lock.withLock { asked += 1 }
            gate.wait()
            return nil
        }
        func release() { for _ in 0..<100 { gate.signal() } }
    }

    func found(_ paths: [String]) -> [FileSearchRanking.Found] { paths.map { FileSearchRanking.Found(path: $0) } }

    @Test func aLookupThatNeverAnswersHoldsMakeForTheBudgetOnly() throws {
        let root = TestScratch.temporary("SpotlightDatesTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let contents = root.appendingPathComponent("Calculator.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleName": "Calculator"], format: .binary, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let stuck = Stuck()
        defer { stuck.release() }
        let files = InstantFiles(index: AppIndex(folders: [root.path], apps: [], home: nil, recheckInterval: 0),
                                 dates: SpotlightDates(budget: 0.3, lookup: stuck.lookup))
        let started = Date()
        var makes = 0
        for _ in 0..<20 where stuck.count == 0 {
            makes += 1
            let made = DispatchSemaphore(value: 0)
            Thread {
                files.make(history: OpenHistory())
                made.signal()
            }.start()
            #expect(made.wait(timeout: .now() + 60) == .success, "make waited on Spotlight for good")
        }
        #expect(files.results("calc", history: OpenHistory()).map(\.name) == ["Calculator"], "listed, undated")
        #expect(stuck.count == 1, "Spotlight asked once, \(makes) makes in \(Date().timeIntervalSince(started)) s")
    }

    @Test func datesThatComeInTimeAreKept() {
        let used = Date(timeIntervalSince1970: 1_700_000_000), changed = Date(timeIntervalSince1970: 1_600_000_000)
        let dates = SpotlightDates(budget: 60) { $0 == "/a" ? (used, changed) : nil }
        let dated = dates.dated(found(["/a", "/b"]))
        #expect(dated[0].lastUsed == used && dated[0].modified == changed)
        #expect(dated[1].lastUsed == nil && dated[1].modified == nil)
    }

    @Test func theFoldersMacOSAsksAboutAreNotLookedUpInSpotlight() throws {
        let home = TestScratch.temporary("SpotlightDatesTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for folder in ["Desktop", "Documents", "Downloads"] {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        let asked = Asked()
        let dates = SpotlightDates(budget: 60) { asked.add($0) }
        let index = AppIndex(folders: [], apps: [], home: home.path)
        let files = InstantFiles(index: index, dates: dates)
        files.make(history: OpenHistory())
        #expect(asked.paths.isEmpty, "each of these makes macOS ask for the folder: \(asked.paths)")
        #expect(files.results("documents", history: OpenHistory()).first?.path == home.path + "/Documents")
        let places = index.apps().map { FileSearchRanking.Found(path: $0.path, names: $0.names, isPlace: $0.isPlace) }
        #expect(!places.isEmpty && dates.dated(places).allSatisfy { $0.modified != nil }, "a place keeps the day it changed")
        #expect(dates.dated(found(["/a"])).count == 1 && asked.paths == ["/a"])
    }

    final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [String] = []
        var paths: [String] { lock.withLock { all } }
        func add(_ path: String) -> SpotlightDates.Dates? {
            lock.withLock { all.append(path) }
            return nil
        }
    }

    @Test func whileOneIsStuckNoneIsStartedAndTheyComeBackOnceItReturns() {
        let stuck = Stuck()
        let budget: TimeInterval = 1
        let dates = SpotlightDates(budget: budget, lookup: stuck.lookup)
        let until = Date().addingTimeInterval(60)
        while stuck.count == 0, Date() < until { _ = dates.dated(found(["/a", "/b"])) }
        #expect(stuck.count == 1)
        let again = Date()
        #expect(dates.dated(found(["/c"])).first?.lastUsed == nil)
        #expect(Date().timeIntervalSince(again) < budget && stuck.count == 1, "no lookup while the first is stuck")
        stuck.release()
        while stuck.count < 2, Date() < until { _ = dates.dated(found(["/d"])) }
        #expect(stuck.count > 1)
    }
}
