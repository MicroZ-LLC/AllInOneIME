import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite("What the user taught Rime outlives a pack: librime", .enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
struct PackUserDataRimeAcceptanceTests {
    @Test func learnedWordsAndRemovedCandidatesSurviveASwitchAndTheWayBack() throws { try PackSwitchRime.run("user-data", "user-data-next-start") }

    static let removed = ["你好"]

    static func addMarker(_ pack: URL) throws {
        let symbols = try String(contentsOf: pack.appendingPathComponent("symbols_v.yaml"), encoding: .utf8)
        try RimeWithPacks.write(Data((symbols + "\n  'vpackb': [\"第二包\"]\n").utf8), to: "symbols_v.yaml", of: pack)
    }

    static func forget(_ word: String, typing keys: String, in session: RimeSession) throws {
        session.clearComposition()
        type(keys, into: session)
        let row = try #require(session.snapshot().candidates.firstIndex { $0.text == word }, "\(word) wasn't learned")
        #expect(session.deleteCandidate(onPage: row), "\(word) couldn't be removed")
        session.clearComposition()
    }

    static func expectAllThere(newPack: Bool, _ when: String) throws {
        let session = try RimeTyping.session()
        session.setRemovedCandidates(removed)
        #expect(RimeTyping.candidates("vpackb", in: session).contains("第二包") == newPack, "\(when): the wrong pack types")
        #expect(RimeTyping.candidates("jihu", in: session).contains("鸡虎"), "\(when): the learned word is gone")
        #expect(!RimeTyping.candidates("yahu", in: session).contains("鸭虎"), "\(when): a learned word that was removed is back")
        let greetings = RimeTyping.candidates("nihao", in: session)
        #expect(!greetings.isEmpty && !greetings.contains("你好"), "\(when): a removed candidate is back: \(greetings)")
    }

    static let scenarios: [String: PackSwitchRime.Scenario] = [
        "user-data": { root in
            let rime = try RimeWithPacks.started(root)
            let session = try RimeTyping.session()
            #expect(!RimeTyping.candidates("jihu", in: session).contains("鸡虎"), "no word of the dictionaries")
            #expect(RimeTyping.candidates("nihao", in: session).contains("你好"))
            try RimeTyping.put(["鸡", "虎"], typing: "jihu", in: session)
            try RimeTyping.put(["鸭", "虎"], typing: "yahu", in: session)
            try forget("鸭虎", typing: "yahu", in: session)
            try expectAllThere(newPack: false, "before the switch")

            let earlier = try rime.putIn(rime.make("1.2.0", change: addMarker))
            try rime.redeploy()
            #expect(RimeService.shared.types(.full) == true)
            try expectAllThere(newPack: true, "with the new pack")
            let other = try RimeTyping.session()
            try RimeTyping.put(["鹅", "虎"], typing: "ehu", in: other)

            try rime.putIn(earlier)
            try rime.redeploy()
            #expect(RimeService.shared.types(.full) == true)
            try expectAllThere(newPack: false, "back with the pack before")
            #expect(RimeTyping.candidates("ehu", in: try RimeTyping.session()).contains("鹅虎"), "a word learned with the new pack is gone")
        },

        "user-data-next-start": { root in
            let rime = try RimeWithPacks(root)
            try rime.start()
            try expectAllThere(newPack: false, "after the next start")
        },
    ]
}
