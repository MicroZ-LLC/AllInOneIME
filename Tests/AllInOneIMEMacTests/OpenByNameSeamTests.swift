import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

struct OpenByNameSeamTests {
    func inBackground<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in Thread { continuation.resume(returning: body()) }.start() }
    }

    func open(yesterday: Int, month: Int) async -> (rows: [String], days: [Int?]) {
        let (spotlight, asked) = InstantFilesTests.scripted {
            OpenFillsRowsTests.notes($0.days == 1 ? yesterday : $0.days == 30 ? month : 20)
        }
        let keywords = FileSearchRanking.keywords(in: "notes")
        let rows = await inBackground {
            FileSearchRanking.search("notes", limit: 8, history: OpenHistory(), isCandidate: FileSearch.isCandidate,
                                     byName: FileSearch.byName(limit: 8, keywords: keywords, places: [], opened: [], with: spotlight),
                                     byContent: { _ in [] }).map(\.path)
        }
        return (rows, asked.withLock { $0 }.map(\.days))
    }

    @Test func openByNameListsEightRowsWhenTheRecentStepsFindSixFiles() async {
        let paths = OpenFillsRowsTests.paths(8)
        let tooFew = await open(yesterday: 2, month: 6)
        #expect(tooFew.days == [1, 30, nil], "6 files since the month began don't fill 8 rows: all the matches are asked")
        #expect(tooFew.rows == paths, "\(tooFew.rows.count) rows")
        let nothingNew = await open(yesterday: 7, month: 7)
        #expect(nothingNew.days == [1, 30, nil], "the month's 7 are yesterday's 7")
        #expect(nothingNew.rows == paths, "\(nothingNew.rows.count) rows")
        #expect(await open(yesterday: 2, month: 9) == (paths, [1, 30]), "the month's 9 files fill them")
        #expect(await open(yesterday: 8, month: 12) == (paths, [1]), "yesterday's 8 fill them")
    }

    @Test func openByNameAsksTheScopesAndAddsWhatWasOpenedBefore() async {
        let opened = [FileSearchRanking.Found(path: OpenFillsRowsTests.home + "/Desktop/notes kept.txt")]
        let (spotlight, asked) = InstantFilesTests.scripted { $0.days == nil ? OpenFillsRowsTests.notes(3) : [] }
        let found = await inBackground {
            FileSearch.byName(limit: 8, keywords: ["notes"], places: [], opened: opened, with: spotlight)(["notes"])
        }
        #expect(found == OpenFillsRowsTests.notes(3) + opened)
        let scopes = FileSearch.scopes()
        let days: [Int?] = [1, 30, nil]
        #expect(asked.withLock { $0 } == days.map { InstantFilesTests.Asked(keyword: "notes", scopes: scopes, days: $0) })
    }
}
