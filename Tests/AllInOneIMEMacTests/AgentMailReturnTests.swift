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

    @Test(arguments: ["agent-mail-typed-at-once", "agent-mail-typed-through"])
    func aMailTheUserGoesOnWithRightAfterAskingIsOnlyTold(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["outcome"] == "notKept" && report["puts"] == "0", "what was typed since is taken for the mail as asked: \(report)")
        #expect(report["listed"] == "none" && report["watching"] == "false", "\(report)")
    }

    @Test func aResultThatCannotGoInIsToldAfterAWhile() throws {
        let report = try ControllerOffMainChild.run("agent-mail-secure")
        #expect(report["outcome"] == "soon" && report["puts"] == "0", "\(report)")
        #expect(report["settled"] == "told Hi Bob,\\nhere they are." && report["watching"] == "false", "the user never hears of it: \(report)")
    }

    @Test func aTaskInSlackAndOneInAMailBothComeBack() throws {
        let report = try ControllerOffMainChild.run("agent-mail-and-slack")
        #expect(report["outcome"] == "settled" && report["puts"] == "1", "\(report)")
        #expect(report["slackOutcome"] == "settled" && report["slackBox"] == "A sum", "\(report)")
    }

    @Test func aSubjectLineIsNoPlaceForAResult() throws {
        let report = try ControllerOffMainChild.run("agent-mail-subject")
        #expect(report["outcome"] == "notKept" && report["puts"] == "0" && report["listed"] == "none", "\(report)")
    }

    @Test func aTaskAskedInASubjectLineIsNotSaidToComeBack() throws {
        let report = try ControllerOffMainChild.run("agent-mail-one-line")
        #expect(report["line"] == "true" && report["lines"] == "false", "\(report)")
        #expect(report["kept"] == "false", "said to come back to the email, where it can't: \(report)")
    }

    @Test func aResultIsNotOfferedInAnotherMail() throws {
        let report = try ControllerOffMainChild.run("agent-mail-elsewhere")
        #expect(report["inAnotherMail"] == "false", "its Return would put it into a mail it wasn't asked in: \(report)")
        #expect(report["inAnotherNote"] == "true", "\(report)")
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
        private var slackText = ""

        func set(_ name: String, _ text: String, caret: Range<Int>) { lock.withLock { mails[name] = Mail(text: text, caret: caret) } }
        func remove(_ name: String) { lock.withLock { mails[name] = nil } }
        func focus(_ name: String) { lock.withLock { focus = name } }
        func text(_ name: String) -> String { lock.withLock { mails[name]?.text.replacingOccurrences(of: "\n", with: "|") ?? "none" } }
        var slackBox: String { lock.withLock { slackText } }

        func text(of field: FieldIdentity) -> String? { field.element as? String == "B" ? slackBox : nil }

        func write(_ text: String, _ field: FieldIdentity) -> Bool {
            guard field.element as? String == "B" else { return false }
            lock.withLock { slackText = text }
            return true
        }

        var puts: Int { lock.withLock { putCount } }
        var onMain: Int { lock.withLock { mainReads } }
        var focused: FieldIdentity? { lock.withLock { FieldIdentity(element: focus as CFString) } }

        func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                if field.element as? String == "B" {
                    return AgentField(app: app, place: AgentReturnRound.ann, pane: AgentMailRound.chat, text: slackText, inFront: inFront, selected: 0..<0)
                }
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
        nonisolated static let chat = AgentPane.chat("D024BE91L", in: "T024BE7LD")
        static var secure = false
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
            keeper.readers = AgentFieldReaders(focused: { _ in mails.focused }, read: { mails.read($0, app: $1, inFront: $2) }, text: { mails.text(of: $0) },
                                               takesLines: { ($0.element as? String) != "S" }, write: { mails.write($0, $1) }, insert: { mails.insert($0, $1) },
                                               end: { $1 }, moveCaret: { _, _ in }, frontmost: { front }, composing: { false },
                                               insertsOnReturn: { false }, secureInput: { secure }, usedWithin: { _ in used.withLock { $0 } },
                                               pressedWithin: { _ in false }, now: { Date() }, filled: {})
            keeper.settled = { id, notPutIn in if id == "task" { settled = notPutIn.map { "told " + $0.replacingOccurrences(of: "\n", with: "\\n") } ?? "in" } }
        }

        private static func typeOn(for times: Int) {
            for count in 0..<times {
                RunLoop.main.run(until: Date().addingTimeInterval(0.2))
                let typed = "\nThanks" + String(repeating: "!", count: count)
                mails.set("M", typed + mail.dropFirst(), caret: typed.count..<typed.count)
                keeper.typed(0)
            }
        }

        private static func askInSlack() {
            keeper.boxes = AgentBoxesSeen()
            front = AgentReturnRound.slack
            mails.focus("B")
            guard let place = AgentPlace(app: AgentReturnRound.slack, place: AgentReturnRound.ann, pane: chat) else { return }
            let began = keeper.keep(place, typedIn: TypedIn(identity: FieldIdentity(element: "B" as CFString), pane: chat))
            began?("chat")
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            front = outlook
            mails.focus("M")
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

        private static func askInALine(at place: AgentPlace) {
            func field(_ role: String) -> FieldIdentity? {
                FocusedField.identity(of: "S" as CFString, role: (.success, role as CFString), subrole: (.noValue, nil))
            }
            let line = field(kAXTextFieldRole)
            AgentReturnRound.say("line", line?.isOneLine == true)
            AgentReturnRound.say("lines", field(kAXTextAreaRole)?.isOneLine == true)
            AgentReturnRound.say("kept", keeper.keep(place, typedIn: TypedIn(identity: line)) != nil)
        }

        private static func sayWhereItIsOffered() {
            let field = FieldIdentity(element: "M" as CFString)
            AgentReturnRound.say("inAnotherMail", AgentSpotAccess.isInItsChat(AgentSpot(app: outlook, field: field)))
            AgentReturnRound.say("inAnotherNote", AgentSpotAccess.isInItsChat(AgentSpot(app: "com.apple.Notes", field: field)))
        }

        static func run(_ way: String) {
            let say = AgentReturnRound.say
            setUp()
            if way == "agent-mail-elsewhere" { return sayWhereItIsOffered() }
            let name = way == "agent-mail-subject" ? "S" : "M"
            mails.set(name, way == "agent-mail-command-still-shown" ? "\n@agent answer Bob\n\nBest,\nAnn\nOn Monday Bob wrote:" : mail, caret: 1..<1)
            if way == "agent-mail-and-slack" { askInSlack() }
            mails.focus(name)
            guard let place = AgentPlace(app: outlook, place: place) else { return say("place", "none") }
            if way == "agent-mail-one-line" { return askInALine(at: place) }
            let began = keeper.keep(place, typedIn: TypedIn(identity: FieldIdentity(element: name as CFString)))
            say("kept", began != nil)
            if way == "agent-mail-quick" { front = "com.apple.Safari" }
            if way == "agent-mail-command-still-shown" {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                mails.set("M", mail, caret: 1..<1)
            }
            if way.hasPrefix("agent-mail-typed") { typeOn(for: way == "agent-mail-typed-through" ? 4 : 1) }
            if way == "agent-mail-typed-through" {
                began?("task")
                typeOn(for: 6)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            if way == "agent-mail-again" { askAgain(at: place, after: began) } else if way != "agent-mail-typed-through" { began?("task") }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            say("listedAtFirst", keeper.shown["task"].map { "\($0.stage)" } ?? "none")
            switch way {
            case "agent-mail-secure": (secure, keeper.longestWaitForMail) = (true, 0.3)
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
            if way == "agent-mail-secure" { RunLoop.main.run(until: Date().addingTimeInterval(0.8)) }
            if way == "agent-mail-and-slack" {
                AgentReturnRound.wait {
                    say("slackOutcome", await keeper.ended("chat", reply: "A sum", succeeded: true))
                }
                say("slackBox", mails.slackBox)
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
