import Foundation
import Testing

@Suite(.serialized)
struct AgentMailReturnTests {
    static let mail = "|||Best,|Ann|On Monday Bob wrote:"

    @Test func theResultGoesInAtTheCaretAndTheSignatureAndTheQuoteStay() throws {
        let report = try ControllerOffMainChild.run("agent-mail")
        #expect(report["kept"] == "true" && report["listedAtFirst"] == "working", "\(report)")
        #expect(report["outcome"] == "settled" && report["settled"] == "in", "\(report)")
        #expect(report["text"] == "|Hi Bob,|here they are.||Best,|Ann|On Monday Bob wrote:", "not at the caret, or something else went: \(report)")
        #expect(report["puts"] == "1" && report["onMain"] == "0", "\(report)")
        #expect(report["listed"] == "putIn" && report["watching"] == "false", "\(report)")
    }

    @Test func aMailAskedInAndLeftAtOnceStillGetsItsResult() throws {
        let report = try ControllerOffMainChild.run("agent-mail-quick")
        #expect(report["outcome"] == "settled" && report["settled"] == "in" && report["puts"] == "1", "\(report)")
    }

    @Test func whatIsStillBeingTakenOutOfTheMailIsNotTakenForItsText() throws {
        let report = try ControllerOffMainChild.run("agent-mail-command-still-shown")
        #expect(report["settled"] == "in" && report["text"] == "|Hi Bob,|here they are.||Best,|Ann|On Monday Bob wrote:", "\(report)")
    }

    @Test(arguments: ["agent-mail-went-on", "agent-mail-caret-moved", "agent-mail-selected", "agent-mail-closed", "agent-mail-emptied"])
    func aMailThatIsNoLongerAsItWasGetsNothingAndTheResultIsTold(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["puts"] == "0", "\(report)")
        #expect(report["settled"] == "told Hi Bob,\\nhere they are.", "the user isn't told the result: \(report)")
        #expect(report["listed"] == "none" && report["watching"] == "false", "the task list still promises to bring it back: \(report)")
    }

    @Test func aResultWaitsWhileTheUserTypesInAnotherMail() throws {
        let report = try ControllerOffMainChild.run("agent-mail-other")
        #expect(report["outcome"] == "soon" && report["whileTyping"] == "0", "\(report)")
        #expect(report["settled"] == "in" && report["puts"] == "1" && report["other"] == "Dear Carl", "\(report)")
    }

    @Test func aResultHeldBackByTypingGoesInOnceTheUserIsInAnotherApp() throws {
        let report = try ControllerOffMainChild.run("agent-mail-other-left")
        #expect(report["outcome"] == "soon" && report["whileTyping"] == "0", "\(report)")
        #expect(report["settled"] == "in" && report["puts"] == "1" && report["other"] == "Dear Carl", "\(report)")
    }

    @Test func askedAgainFurtherDownTheFirstResultIsToldAndTheSecondGoesIn() throws {
        let report = try ControllerOffMainChild.run("agent-mail-again")
        #expect(report["firstListed"] == "none" && report["firstOutcome"] == "notKept", "it would go in where the second was asked: \(report)")
        #expect(report["settled"] == "in" && report["puts"] == "1" && report["watching"] == "false", "\(report)")
        #expect(report["text"] == "|Numbers:Hi Bob,|here they are.||Best,|Ann|On Monday Bob wrote:", "\(report)")
    }

    @Test func aSubjectLineIsNoPlaceForAResult() throws {
        let report = try ControllerOffMainChild.run("agent-mail-subject")
        #expect(report["outcome"] == "notKept" && report["puts"] == "0" && report["listed"] == "none", "\(report)")
    }
}

enum AgentMailHarness {
    static let swift = #"""


    final class FakeMails: @unchecked Sendable {
        struct Mail { var text: String, caret: Range<Int> }
        private let lock = NSLock()
        private var mails: [String: Mail] = [:]
        private var focus = "M"
        private var putCount = 0
        private var mainReads = 0

        func set(_ name: String, _ text: String, caret: Range<Int>) { lock.withLock { mails[name] = Mail(text: text, caret: caret) } }
        func remove(_ name: String) { lock.withLock { mails[name] = nil } }
        func focus(_ name: String) { lock.withLock { focus = name } }
        func text(_ name: String) -> String { lock.withLock { mails[name]?.text.replacingOccurrences(of: "\n", with: "|") ?? "none" } }
        var puts: Int { lock.withLock { putCount } }
        var onMain: Int { lock.withLock { mainReads } }
        var focused: FieldIdentity? { lock.withLock { FieldIdentity(element: focus as CFString) } }

        func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let mail = mails[field.element as? String ?? ""] else { return nil }
                return AgentField(app: app, place: AgentMailRound.place, text: mail.text, inFront: inFront, selected: mail.caret)
            }
        }

        func insert(_ text: String, _ field: FieldIdentity) -> Bool {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let name = field.element as? String, var mail = mails[name] else { return false }
                let at = mail.text.index(mail.text.startIndex, offsetBy: mail.caret.lowerBound)
                mail.text.insert(contentsOf: text, at: at)
                let end = mail.caret.lowerBound + text.count
                mail.caret = end..<end
                mails[name] = mail
                putCount += 1
                return true
            }
        }
    }

    @MainActor
    enum AgentMailRound {
        static let outlook = "com.microsoft.Outlook"
        nonisolated static let place = FieldPlace(window: "Re: Q3 - numbers", label: "Message body")
        static let mail = "\n\n\nBest,\nAnn\nOn Monday Bob wrote:"
        static let mails = FakeMails()
        static let used = Locked(initialState: false)
        static var front: String? = outlook
        static var settled = ""
        static let keeper = AgentReturnKeeper()

        static func setUp() {
            let (mails, used) = (mails, used)
            keeper.interval = 60
            keeper.boxes = AgentBoxesSeen(settling: 0)
            keeper.readers = AgentFieldReaders(focused: { _ in mails.focused }, read: { mails.read($0, app: $1, inFront: $2) }, text: { _ in nil },
                                               takesLines: { ($0.element as? String) != "S" }, write: { _, _ in false }, insert: { mails.insert($0, $1) },
                                               end: { $1 }, moveCaret: { _, _ in }, frontmost: { front }, composing: { false },
                                               insertsOnReturn: { false }, secureInput: { false }, usedWithin: { _ in used.withLock { $0 } },
                                               pressedWithin: { _ in false }, now: { Date() }, filled: {})
            keeper.settled = { id, notPutIn in if id == "task" { settled = notPutIn.map { "told " + $0.replacingOccurrences(of: "\n", with: "\\n") } ?? "in" } }
        }

        private static func askAgain(at place: AgentPlace, after first: (@Sendable (String) -> Void)?) {
            first?("first")
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            mails.set("M", "\nNumbers:" + mail.dropFirst(), caret: 9..<9)
            let began = keeper.keep(place, typedIn: TypedIn(identity: FieldIdentity(element: "M" as CFString)))
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            began?("task")
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            AgentReturnRound.say("firstListed", keeper.shown["first"].map { "\($0.stage)" } ?? "none")
            AgentReturnRound.wait {
                AgentReturnRound.say("firstOutcome", await keeper.ended("first", reply: "A sum", succeeded: true))
            }
        }

        static func run(_ way: String) {
            let say = AgentReturnRound.say
            setUp()
            let name = way == "agent-mail-subject" ? "S" : "M"
            mails.set(name, way == "agent-mail-command-still-shown" ? "\n@agent answer Bob\n\nBest,\nAnn\nOn Monday Bob wrote:" : mail, caret: 1..<1)
            mails.focus(name)
            guard let place = AgentPlace(app: outlook, place: place) else { return say("place", "none") }
            let began = keeper.keep(place, typedIn: TypedIn(identity: FieldIdentity(element: name as CFString)))
            say("kept", began != nil)
            if way == "agent-mail-quick" { front = "com.apple.Safari" }
            if way == "agent-mail-command-still-shown" {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                mails.set("M", mail, caret: 1..<1)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            if way == "agent-mail-again" { askAgain(at: place, after: began) } else { began?("task") }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            say("listedAtFirst", keeper.shown["task"].map { "\($0.stage)" } ?? "none")
            switch way {
            case "agent-mail-went-on": mails.set("M", "\nI did it myself" + mail, caret: 16..<16)
            case "agent-mail-caret-moved": mails.set("M", mail, caret: 20..<20)
            case "agent-mail-selected": mails.set("M", mail, caret: 1..<8)
            case "agent-mail-closed": mails.remove("M")
            case "agent-mail-emptied": mails.set("M", "", caret: 0..<0)
            case "agent-mail-other", "agent-mail-other-left":
                mails.set("N", "Dear Carl", caret: 9..<9)
                mails.focus("N")
                used.withLock { $0 = true }
                keeper.typed(0)
            default: front = "com.apple.Safari"
            }
            AgentReturnRound.wait {
                say("outcome", await keeper.ended("task", reply: "Hi Bob,\nhere they are.", succeeded: true))
            }
            if way.hasPrefix("agent-mail-other") {
                say("whileTyping", mails.puts)
                if way == "agent-mail-other-left" { front = "com.apple.Safari" }
                used.withLock { $0 = false }
                AgentReturnRound.wait { await keeper.look() }
                say("other", mails.text("N"))
            }
            say("text", mails.text("M"))
            say("puts", mails.puts)
            say("settled", settled)
            say("onMain", mails.onMain)
            say("listed", keeper.shown["task"].map { "\($0.stage)" } ?? "none")
            say("watching", keeper.isWatching)
        }
    }
    """#
}
