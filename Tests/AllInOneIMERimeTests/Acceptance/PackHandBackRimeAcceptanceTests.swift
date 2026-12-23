import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite("A session handed back: librime", .enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
struct PackHandBackRimeAcceptanceTests {
    @Test func theNextSessionIsTheOneHandedBackWithNothingLeftInIt() throws { try PackSwitchRime.run("hand-back-clean") }
    @Test func aSessionHandedBackLearnsAgain() throws { try PackSwitchRime.run("hand-back-learns") }
    @Test func aSessionFromBeforeARedeployOrASyncIsNeverGivenAgain() throws { try PackSwitchRime.run("hand-back-old") }
    @Test func ofTwoHandedBackOneIsKeptAndNothingIsGivenTwice() throws { try PackSwitchRime.run("hand-back-two") }

    static let scenarios: [String: PackSwitchRime.Scenario] = [
        "hand-back-clean": { root in
            _ = try RimeWithPacks.started(root)
            let service = RimeService.shared
            let session = try RimeTyping.session()

            func handBack(_ before: String) throws {
                service.handBack(session)
                let next = try RimeTyping.session()
                #expect(next === session, "\(before): the next session is another one")
                RimeTyping.expectClean(next, before)
            }

            type("ni", into: session)
            #expect(session.snapshot().isComposing)
            try handBack("two keys were typed")

            type("jihu", into: session)
            try RimeTyping.pick("鸡", in: session)
            #expect(session.snapshot().isComposing)
            try handBack("one of two characters was picked")

            type("nihao ", into: session)
            try handBack("a word was confirmed and not taken")

            session.learns = false
            type("nihao ", into: session)
            try handBack("a word was confirmed in a session that doesn't learn, and not taken")

            #expect(RimeTyping.candidates("nihao", in: session).contains("你好"), "it types")
        },

        "hand-back-learns": { root in
            let rime = try RimeWithPacks.started(root)
            let session = try RimeTyping.session()
            #expect(!RimeTyping.candidates("jihu", in: session).contains("鸡虎"), "no word of the dictionaries")
            session.learns = false
            try RimeTyping.put(["鸡", "虎"], typing: "jihu", in: session)
            #expect(!RimeTyping.candidates("jihu", in: session).contains("鸡虎"), "not learned while it doesn't learn")

            RimeService.shared.handBack(session)
            let next = try RimeTyping.session()
            #expect(next === session)
            try RimeTyping.put(["鸡", "虎"], typing: "jihu", in: next)
            #expect(RimeTyping.candidates("jihu", in: next).contains("鸡虎"), "the word typed after it was handed back isn't learned")
            #expect(try rime.learnedWords().contains { $0.contains("鸡虎") })
        },

        "hand-back-old": { root in
            let rime = try RimeWithPacks.started(root)
            let service = RimeService.shared
            let restarts: [(String, () throws -> Void)] = [
                ("a redeploy", { service.redeploy() }),
                ("a sync", { try #require(service.syncUserData()) }),
            ]
            for (what, restart) in restarts {
                let early = try RimeTyping.session(), late = try RimeTyping.session()
                service.handBack(early)
                try restart()
                try rime.waitUntilReady()
                #expect(!early.isValid && !late.isValid, "\(what) ends the sessions")
                service.handBack(late)

                let fresh = try RimeTyping.session()
                #expect(fresh !== early, "\(what): the session handed back before it is given again")
                #expect(fresh !== late, "\(what): the session handed back after it is given again")
                #expect(fresh.isValid && RimeTyping.candidates("nihao", in: fresh).contains("你好"), "\(what): the next session types")

                service.handBack(early)
                service.handBack(fresh)
                let next = try RimeTyping.session()
                #expect(next === fresh, "\(what): an old session takes the place of one that types")
            }
        },

        "hand-back-two": { root in
            _ = try RimeWithPacks.started(root)
            let service = RimeService.shared
            let first = try RimeTyping.session(), second = try RimeTyping.session()
            #expect(first !== second)
            service.handBack(first)
            service.handBack(second)
            let next = try RimeTyping.session(), after = try RimeTyping.session()
            #expect(next === first || next === second, "one of the two is kept")
            #expect(after !== first && after !== second, "the other one is not")
            #expect(next.id != after.id)
            type("ni", into: next)
            #expect(next.snapshot().isComposing && !after.snapshot().isComposing, "keys of one session show up in the other")

            service.handBack(next)
            service.handBack(next)
            let again = try RimeTyping.session(), other = try RimeTyping.session()
            #expect(again === next, "the same one handed back twice is kept")
            #expect(other !== next, "the same one handed back twice is given twice")
        },
    ]
}
