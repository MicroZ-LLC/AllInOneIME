import Foundation
import Testing
@testable import AllInOneIMECore

// Written from the spec by a separate agent (AGENTS.md rules 11, 20). Reproduces a bug seen on the owner's iMac (release
// candidate 0.7.8, aio-notes/layout078/GPT-CRITIQUE.md: "test unsupported reply claims"): @reply's suggestions claimed
// things the user never said and the context never showed ("I've checked the photos", "the room and projector are
// confirmed"), which the user would send as their own. Spec: `@reply`'s instructions (`Prompt.replySystem`) tell the
// model not to claim actions, checks, bookings or facts that aren't in the message or the context; where something is
// unknown, a reply doesn't assert it (or asks). The wording is the implementer's: only key phrases are checked.
struct ReplyNoInventedFactsTests {
    static let forbids = ["don't claim", "do not claim", "never claim", "don't invent", "do not invent", "never invent",
                          "don't make up", "do not make up", "never make up", "don't assert", "do not assert", "never assert",
                          "don't state as fact", "never state as fact"]
    static let scope = ["not in the message", "not in the context", "isn't in the message", "isn't in the context",
                        "not in the tags", "isn't in the tags", "not given", "not stated", "nothing in the", "not shown"]
    static let unknown = ["unknown", "not known", "isn't known", "don't know", "doesn't know", "unsure", "not sure"]

    static var everyPrompt: [(String, String)] {
        AppTone.allCases.flatMap { tone in
            [AppClass.chat, .mail, .other].map { ("\(tone)/\($0)", Prompt.replySystem(tone: tone, appClass: $0).lowercased()) }
        }
    }

    @Test func theInstructionsForbidClaimsNotInTheMessageOrContext() {
        for (name, prompt) in Self.everyPrompt {
            #expect(Self.forbids.contains(where: prompt.contains), "\(name): no rule against invented claims")
            #expect(Self.scope.contains(where: prompt.contains), "\(name): the rule doesn't say 'not in the message/context'")
        }
    }

    @Test func theInstructionsNameActionsAndFactsAsWhatIsNotClaimed() {
        // Actions done ("I've checked"), checks, bookings or confirmations, facts: the kinds seen made up.
        for (name, prompt) in Self.everyPrompt {
            #expect(["action", "done", "checked", "check"].contains(where: prompt.contains), "\(name): actions/checks not named")
            #expect(["booking", "booked", "confirm", "fact"].contains(where: prompt.contains), "\(name): bookings/facts not named")
        }
    }

    @Test func theInstructionsSayWhatToDoWhenSomethingIsUnknown() {
        for (name, prompt) in Self.everyPrompt {
            #expect(Self.unknown.contains(where: prompt.contains), "\(name): nothing on what isn't known")
            #expect(prompt.contains("ask") || prompt.contains("without"), "\(name): no 'ask' or 'without asserting it'")
        }
    }

    /// The wording changed: replies cached under the old one (made-up claims included) aren't served again.
    @Test func theReplyCacheVersionWasBumped() {
        #expect(Prompt.replyVersion > 2, "replyVersion \(Prompt.replyVersion): bump it with the new rule")
    }
}
