import Foundation
import Testing

struct LeftOverPagesSourceTests {
    typealias Source = FollowUpFront078Source

    static let file = "\(Source.executable)/PageContextReader.swift"
    static let writes = ["removeObject(", "UserDefaults.standard.set("]

    static func releases() throws -> [Source.Function] {
        try Source.functions(in: file).filter { $0.name == "releaseLeftOver" }
    }

    static func look() throws -> String {
        try #require(try releases().first { $0.body.contains("LeftOverPages(") }, "no releaseLeftOver sorts the apps with LeftOverPages").body
    }

    static func start() throws -> String {
        try #require(try releases().first { $0.body.contains("array(forKey: ownedKey)") }, "no releaseLeftOver reads the saved list").body
    }

    static func remember() throws -> String {
        try #require(try Source.functions(in: file).first { $0.name == "remember" }, "no remember").body
    }

    static func captured(_ pattern: String, in code: String) throws -> String? {
        try NSRegularExpression(pattern: pattern).firstMatch(in: code, range: NSRange(code.startIndex..., in: code))
            .flatMap { Range($0.range(at: 1), in: code) }.map { String(code[$0]) }
    }

    static func found(in look: String) throws -> String {
        try #require(try captured(#"\blet\s+(\w+)\s*=\s*LeftOverPages\("#, in: look), "the sorted apps have no name: \(look)")
    }

    @Test func l2_whatIsLeftForLaterStaysInTheSavedListWithWhatThisRunSwitchedOn() throws {
        let look = try Self.look(), found = try Self.found(in: look)
        let kept = try #require(try Self.captured(#"\b(\w+)\s*=\s*Set\(\#(found)\.later\)"#, in: look), "what is in later isn't kept: \(look)")
        let keeping = try #require(look.range(of: "Set(\(found).later)"))
        #expect(Source.first(of: [], calling: ["remember"], in: look, from: keeping.upperBound) != nil, "it isn't saved after that: \(look)")
        let remember = try Self.remember()
        let list = try #require(try Self.captured(#"\blet\s+(\w+)\s*=\s*(?:owned\.union\(\#(kept)\)|\#(kept)\.union\(owned\))"#, in: remember),
                                "the saved list isn't what is owned together with \(kept): \(remember)")
        #expect(remember.contains("if \(list).isEmpty"), "the list is emptied by another measure than \(list): \(remember)")
        #expect(remember.range(of: #"\.set\(\#(list)\b[^\n]*forKey:\s*ownedKey"#, options: .regularExpression) != nil,
                "what is saved isn't \(list): \(remember)")
    }

    @Test func l2_whatIsLeftForLaterIsLookedAtAgainAfterTheRetryTime() throws {
        let look = try Self.look(), found = try Self.found(in: look)
        let again = #"asyncAfter\(deadline:\s*\.now\(\)\s*\+\s*ChromiumApps\.Known\.retry\b(?!\s*[-*/])[^\n{]*\{\s*releaseLeftOver\(\#(found)\.later,\s*looks:\s*looks\s*-\s*1\)"#
        #expect(look.range(of: again, options: .regularExpression) != nil,
                "later isn't looked at again, one look less, after ChromiumApps.Known.retry: \(look)")
    }

    @Test func l2_theAppsAreLookedAtFiveTimesAtMost() throws {
        let look = try Self.look(), start = try Self.start()
        let first = try #require(try Self.captured(#"\breleaseLeftOver\([^\n]*looks:\s*(\w+)\)"#, in: start), "the first look has no number: \(start)")
        let code = try AuditCSource.code(Self.file)
        let looks = try Int(first) ?? Self.captured(#"\blet\s+\#(first)\s*(?::\s*Int\s*)?=\s*(\d+)"#, in: code).flatMap(Int.init)
        #expect(looks == 5, "\(first) isn't 5")
        let last = try #require(look.range(of: #"\bguard\b[^\n]*\blooks\s*>\s*1\b[^\n]*\breturn\b"#, options: .regularExpression),
                                "the last look isn't the last: \(look)")
        let again = try #require(look.range(of: "asyncAfter("), "no other look: \(look)")
        #expect(last.upperBound <= again.lowerBound, "looked at again before the looks are counted: \(look)")
    }

    @Test func l2_theSavedListIsNotEmptiedBeforeTheAppsWereLookedAt() throws {
        let look = try Self.look(), start = try Self.start()
        #expect(Source.first(of: Self.writes, calling: ["remember"], in: start, from: start.startIndex) == nil,
                "the saved list is changed before the look: \(start)")
        let sorted = try #require(look.range(of: "LeftOverPages("))
        let written = try #require(Source.first(of: Self.writes, calling: ["remember"], in: look, from: look.startIndex), "never saved: \(look)")
        let switchedOff = try #require(Source.first(of: [], calling: ["turnOff"], in: look, from: look.startIndex), "never switched off: \(look)")
        #expect(sorted.upperBound <= written && switchedOff < written, "the saved list is changed before the apps were looked at: \(look)")
    }
}
