import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

/// `@open`'s name search stops asking Spotlight once what it found fills the rows (`FileSearch.fillsRows`), and a row
/// is a file: `FileSearchRanking.search` lists each file once, however many steps found it. The month's query
/// (`FileSearch.recentDays`) finds what was used or changed since yesterday too, so what the steps found holds
/// yesterday's files twice, and each of them is still one row. With 20 files named "notes", 2 used since yesterday and
/// 6 in the last 30 days (those 2 among them), the recent ones are 6 files: too few for 8 rows, so all the matches are
/// asked and 8 rows listed. (Found 2026-12-17: `fillsRows` counted 2 + 6 = 8, so `@open` stopped at the month's query
/// and listed 6 rows.)
struct OpenFillsRowsTests {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    /// The latest `count` of the 20 files named "notes", latest first: what a step that finds `count` of them answers
    /// (the month's holds yesterday's). Each changed a day before the one before it (from a fixed day: the same files
    /// each time), so the rows are the latest.
    static func notes(_ count: Int) -> [FileSearchRanking.Found] {
        let latest = Date(timeIntervalSinceReferenceDate: 788_000_000)
        return (0..<count).map { index in
            FileSearchRanking.Found(path: home + "/Documents/notes \(index).txt", modified: latest.addingTimeInterval(-Double(index) * 86_400))
        }
    }

    static func paths(_ count: Int) -> [String] { notes(count).map(\.path) }

    /// `body` on a thread of its own (it blocks), awaited (as `InstantFilesTests.inBackground`).
    func inBackground<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in Thread { continuation.resume(returning: body()) }.start() }
    }

    @Test func aFileTwoStepsFoundFillsOneRow() {
        func fills(_ found: [FileSearchRanking.Found]) -> Bool {
            FileSearch.fillsRows(found, limit: 8, keywords: ["notes"], places: [])
        }
        #expect(!fills(Self.notes(2) + Self.notes(6)), "yesterday's 2 and the month's 6 (those 2 among them) are 6 files")
        #expect(!fills(Self.notes(7) + Self.notes(7)), "the month found nothing more than yesterday's 7")
        #expect(!fills(Self.notes(4) + Self.notes(4)), "4 files, each found twice")
        #expect(fills(Self.notes(2) + Self.notes(8)), "8 files")
        #expect(fills(Self.notes(8)), "8 files, once each")
    }

    /// What `@open` lists for "notes" (`FileSearchRanking.search`, 8 rows) when Spotlight's query of yesterday finds
    /// `yesterday` of the files named so and the month's `month` (all of them: 20), and the days asked. The search by
    /// name is `FileSearch.search`'s own `byName` closure, copied here so that this runs before `FileSearch.byName` (the
    /// helper both use: `OpenByNameSeamTests`) exists. No app index (`AppIndex.shared` can't be replaced: no places)
    /// and nothing opened before.
    func open(yesterday: Int, month: Int) async -> (rows: [String], days: [Int?]) {
        let (spotlight, asked) = InstantFilesTests.scripted { Self.notes($0.days == 1 ? yesterday : $0.days == 30 ? month : 20) }
        let keywords = FileSearchRanking.keywords(in: "notes")
        let rows = await inBackground {
            // As `FileSearch.search` has it (FileSearch.swift, its `byName`).
            func byName(_ searched: [String]) -> [FileSearchRanking.Found] {
                let found = spotlight.names(each: searched, in: FileSearch.scopes(), recentFirst: FileSearch.recentDays, enough: { found in
                    FileSearch.fillsRows(found, limit: 8, keywords: keywords, places: [])
                }) ?? []
                return found.flatMap { $0 }
            }
            return FileSearchRanking.search("notes", limit: 8, history: OpenHistory(), isCandidate: FileSearch.isCandidate,
                                            byName: byName, byContent: { _ in [] }).map(\.path)
        }
        return (rows, asked.withLock { $0 }.map(\.days))
    }

    @Test func openListsEightRowsWhenTheRecentStepsFindSixFiles() async {
        let tooFew = await open(yesterday: 2, month: 6)
        #expect(tooFew.days == [1, 30, nil], "6 files since the month began don't fill 8 rows: all the matches are asked")
        #expect(tooFew.rows == Self.paths(8), "\(tooFew.rows.count) rows")
        let nothingNew = await open(yesterday: 7, month: 7)
        #expect(nothingNew.days == [1, 30, nil], "the month's 7 are yesterday's 7")
        #expect(nothingNew.rows == Self.paths(8), "\(nothingNew.rows.count) rows")
        // As before: the recent ones that are 8 files fill the rows, and nothing older is asked.
        #expect(await open(yesterday: 2, month: 9) == (Self.paths(8), [1, 30]), "the month's 9 files fill them")
        #expect(await open(yesterday: 8, month: 12) == (Self.paths(8), [1]), "yesterday's 8 fill them")
    }
}
