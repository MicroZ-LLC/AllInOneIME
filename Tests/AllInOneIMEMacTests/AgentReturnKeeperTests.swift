import Foundation
import Testing

@Suite(.serialized)
struct AgentReturnKeeperTests {
    @Test func theResultIsPutInItsBoxWhileAnotherAppIsInFront() throws {
        let report = try ControllerOffMainChild.run("agent-behind")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out.", "\(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
        #expect(report["afterReturn"] == "A:It timed out.", "written again on coming back: \(report)")
        #expect(report["settled"] == "in", "\(report)")
        #expect(report["listedAtFirst"] == "working" && report["listed"] == "putIn", "what @tasks says of it: \(report)")
        #expect(report["filled"] == "0", "the input method was told of a box that wasn't in front: \(report)")
        #expect(report["watching"] == "false", "still watching with nothing left to put: \(report)")
        #expect(report["caret"] == "13", "what is typed next goes in front of the result: \(report)")
    }

    @Test func aResultOfSeveralLinesShowsNoEmptyLinesOfItsOwn() throws {
        let report = try ControllerOffMainChild.run("agent-lines")
        #expect(report["outcome"] == "settled" && report["settled"] == "in", "\(report)")
        #expect(report["written"] == "A:one<2028>two<2028><2028>three", "Slack makes an empty line of each \\n: \(report)")
    }

    @Test func inAnotherChatItWaitsUntilTheUserIsBack() throws {
        let report = try ControllerOffMainChild.run("agent-other-chat")
        #expect(report["outcome"] == "waiting" && report["inOtherChat"] == "", "\(report)")
        #expect(report["listedInOtherChat"] == "waiting" && report["listed"] == "putIn", "what @tasks says of it: \(report)")
        #expect(report["changes"] == "working,waiting,putIn", "an open task panel isn't told: \(report)")
        #expect(report["back"] == "B:It timed out.", "the chat's new box isn't the element it was asked in: \(report)")
        #expect(report["filled"] == "1", "the input method wasn't told that the box in front has text now: \(report)")
        #expect(report["caret"] == "13", "what is typed next goes in front of the result: \(report)")
    }

    @Test func aBoxWhoseAddressHasOnlyJustChangedGetsNothingYet() throws {
        let report = try ControllerOffMainChild.run("agent-address-ahead")
        #expect(report["outcome"] == "waiting" && report["atOnce"] == "", "the box may still be the other Ann's: \(report)")
        #expect(report["onceOpen"] == "A:It timed out.", "\(report)")
    }

    @Test func aBoxLeftWhileItWasStillOpeningGetsNothingFromBehind() throws {
        let report = try ControllerOffMainChild.run("agent-left-opening")
        #expect(report["outcome"] == "waiting" && report["behind"] == "", "a draft kept there may not have been shown yet: \(report)")
        #expect(report["back"] == "A:It timed out.", "\(report)")
    }

    @Test func whatIsTypedWhileTheResultComesInKeepsItsCaret() throws {
        let report = try ControllerOffMainChild.run("agent-typed-at-once")
        #expect(report["outcome"] == "settled" && report["text"] == "xIt timed out." && report["caret"] == "1", "\(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
    }

    @Test func whatTheUserWroteStays() throws {
        let report = try ControllerOffMainChild.run("agent-own-text")
        #expect(report["outcome"] == "waiting" && report["written"] == "" && report["filled"] == "0", "\(report)")
    }

    @Test func aDraftKeptWhileALauncherIsOpenKeepsTheBoxForTheUser() throws {
        let report = try ControllerOffMainChild.run("agent-kept-draft")
        #expect(report["outcome"] == "waiting" && report["whileKept"] == "", "the words still in the panel would be dropped: \(report)")
        #expect(report["keptInAnotherApp"] == "A:It timed out.", "a draft kept in another app holds nothing up here: \(report)")
    }

    @Test func leavingRightAfterAskingStillGetsTheResultFromBehind() throws {
        let report = try ControllerOffMainChild.run("agent-quick")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out.", "\(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
    }

    @Test func aNoteTypedJustBeforeLeavingStays() throws {
        let report = try ControllerOffMainChild.run("agent-quick-note")
        #expect(report["outcome"] == "waiting" && report["written"] == "", "\(report)")
        #expect(report["cleared"] == "A:It timed out.", "in front again and emptied, the result comes in: \(report)")
    }

    @Test func aKeyTypedJustBeforeLeavingCountsEvenWhenTheBoxStillReadsEmpty() throws {
        let report = try ControllerOffMainChild.run("agent-quick-key")
        #expect(report["outcome"] == "waiting" && report["written"] == "", "\(report)")
        #expect(report["cleared"] == "A:It timed out.", "\(report)")
    }

    @Test func aNoteThatShowsOnlyAfterLeavingStays() throws {
        let report = try ControllerOffMainChild.run("agent-late-note")
        #expect(report["outcome"] == "waiting" && report["written"] == "", "the read on leaving is older than the note: \(report)")
    }

    @Test func aResultSentRightAwayDoesNotComeBack() throws {
        let report = try ControllerOffMainChild.run("agent-sent-at-once")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out." && report["settled"] == "in", "\(report)")
    }

    @Test func aBoxThatSaysItTookTheResultButDoesNotShowItIsNotBelieved() throws {
        let report = try ControllerOffMainChild.run("agent-not-shown")
        #expect(report["outcome"] == "waiting" && report["written"] == "A:It timed out.", "\(report)")
        #expect(report["back"] == "A:It timed out.,A:It timed out.", "tried once more, in front: \(report)")
        #expect(report["settled"] == "told It timed out.", "never seen in the box: the user is told the result itself: \(report)")
        #expect(report["watching"] == "false", "\(report)")
    }

    @Test func aResultAskedInAThreadComesBackToThatThread() throws {
        let report = try ControllerOffMainChild.run("agent-thread")
        #expect(report["outcome"] == "waiting" && report["inOtherThread"] == "", "\(report)")
        #expect(report["back"] == "B:It timed out.", "\(report)")
    }

    @Test func aBoxThatIsNoChatsBoxGetsNothing() throws {
        let report = try ControllerOffMainChild.run("agent-search")
        #expect(report["untold"] == "false" && report["search"] == "false", "the panel would promise to bring the result back: \(report)")
        #expect(report["chat"] == "true" && report["thread"] == "true", "\(report)")
        #expect(report["outcome"] == "notKept" && report["written"] == "" && report["watching"] == "false", "\(report)")
    }

    @Test func theResultWaitsForAPauseAtTheKeys() throws {
        let report = try ControllerOffMainChild.run("agent-busy")
        #expect(report["outcome"] == "settled" && report["whileTyping"] == "" && report["written"] == "A:It timed out.", "\(report)")
    }

    @Test(arguments: ["agent-types-at-last", "agent-types-at-last-unseen"])
    func whatIsTypedDuringTheLastLookBeforeTheWriteStays(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["outcome"] == "waiting" && report["written"] == "" && report["text"] == "my own words", "\(report)")
        #expect(report["back"] == "A:It timed out.", "in front again and emptied, the result comes in: \(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
    }

    @Test func theCaretInAnotherBoxStaysThere() throws {
        let report = try ControllerOffMainChild.run("agent-elsewhere")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out.", "\(report)")
        #expect(report["caret"] == "0" && report["filled"] == "0", "\(report)")
    }

    @Test func aKeyMacOSHasNotCountedYetCountsAsJustTyped() throws {
        let report = try ControllerOffMainChild.run("agent-key-not-counted")
        #expect(report["justAfterIt"] == "used pressed", "a result can go into a box the user just typed in: \(report)")
        #expect(report["later"] == "", "a key from before holds a result back for too long: \(report)")
    }

    @Test func whatWasHiddenFromClaudeIsBackInTheResult() throws {
        let report = try ControllerOffMainChild.run("agent-hidden")
        #expect(report["written"] == "A:Ask ann@example.com.", "\(report)")
    }

    @Test func whatWasHiddenFromClaudeStaysHiddenInANotification() throws {
        let report = try ControllerOffMainChild.run("agent-hidden-not-shown")
        #expect(report["written"] == "A:Ask ann@example.com.,A:Ask ann@example.com.", "\(report)")
        #expect(report["settled"] == "told Ask [EMAIL_1].", "a notification shows on the lock screen: \(report)")
    }

    @Test func aResultThatWaitedADayIsToldWhicheverAppIsInFront() throws {
        let report = try ControllerOffMainChild.run("agent-expired")
        #expect(report["outcome"] == "waiting" && report["aDayLater"] == "told It timed out.", "\(report)")
        #expect(report["listed"] == "none", "it no longer goes back to its box: \(report)")
        #expect(report["watching"] == "false" && report["onMain"] == "0", "\(report)")
    }

    @Test func theCaretStaysWhenTheUserGoesToAnotherBoxWhileTheResultComesIn() throws {
        let report = try ControllerOffMainChild.run("agent-focus-moves")
        #expect(report["written"] == "A:It timed out." && report["caret"] == "0", "\(report)")
    }

    @Test func aBoxWhoseFocusSlackDoesNotTellFromBehindGetsItsCaretOnComingBack() throws {
        let report = try ControllerOffMainChild.run("agent-focus-untold")
        #expect(report["outcome"] == "settled" && report["behind"] == "0", "\(report)")
        #expect(report["back"] == "13", "what is typed next goes in front of the result: \(report)")
    }

    @Test(arguments: ["agent-caret-moved", "agent-caret-moved-on-coming-back"])
    func aCaretTheUserMovesWhileItIsStillBeingPlacedStaysThere(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out." && report["settled"] == "in", "\(report)")
        #expect(report["caret"] == "0" && report["later"] == "0", "the user's Home is undone: \(report)")
    }

    @Test(arguments: ["agent-caret-moved-meanwhile", "agent-focus-moved-meanwhile"])
    func aCaretMovedWhileTheEndIsMeasuredStaysThere(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out." && report["settled"] == "in", "\(report)")
        #expect(report["moves"] == "0", "the caret is moved from where the user has just put it: \(report)")
    }

    @Test func aTaskSentAfterItsBoxWentToAnotherChatGoesToNeither() throws {
        let report = try ControllerOffMainChild.run("agent-switched-chat")
        #expect(report["outcome"] == "notKept" && report["written"] == "", "\(report)")
        #expect(report["listed"] == "none", "the task list promises to bring it back: \(report)")
        #expect(report["back"] == "" && report["watching"] == "false", "it goes into the chat the typing began in: \(report)")
    }

    @Test func typingInAnotherAppDoesNotHoldTheResultBack() throws {
        let report = try ControllerOffMainChild.run("agent-typing-elsewhere")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out.", "\(report)")
    }

    @Test(arguments: [("agent-let-go-at-last", ""), ("agent-overtaken-at-last", "task")])
    func aReplyOvertakenWhileItsBoxIsLookedAtDoesNotGoIn(way: String, overtaken: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["asked"] == "true" && report["written"] == "" && report["outcome"] == "settled", "a question goes in after its answer: \(report)")
        #expect(report["overtaken"] == overtaken, "\(report)")
        #expect(report["listed"] == "none" && report["watching"] == "false" && report["timedOut"] == nil, "\(report)")
    }

    @Test func wordsThatComeIntoTheBoxWhileTheTaskIsAskedAboutStayThere() throws {
        let report = try ControllerOffMainChild.run("agent-box-filled-while-asked")
        #expect(report["written"] == "" && report["text"] == "my own words" && report["outcome"] == "waiting", "the user's words are written over: \(report)")
    }

    @Test func aKeyWhoseTextTheBoxDoesNotTellYetKeepsTheBoxForTheUser() throws {
        let report = try ControllerOffMainChild.run("agent-late-key")
        #expect(report["outcome"] == "waiting" && report["written"] == "", "\(report)")
        #expect(report["back"] == "A:It timed out.", "in front, settled and empty, the result comes in: \(report)")
    }

    @Test(arguments: ["agent-inserted-by-return", "agent-taken-at-tap"])
    func aKeyThatPutsTextInTheBoxIsNoSend(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        #expect(report["outcome"] == "waiting" && report["written"] == "", "the box doesn't tell the text yet: \(report)")
        #expect(report["back"] == "A:It timed out.", "in front, settled and empty, the result comes in: \(report)")
    }

    @Test func aTaskStartedBeforeItsBoxWasLookedAtStillComesBack() throws {
        let report = try ControllerOffMainChild.run("agent-started-first")
        #expect(report["outcome"] == "settled" && report["written"] == "A:It timed out.", "\(report)")
    }

    @Test func aWriteThatTimesOutMayHaveGoneInAndIsNotDoneAgainOnceTheUserPressedReturn() throws {
        let report = try ControllerOffMainChild.run("agent-late-write")
        #expect(report["mayHaveTaken"] == "true,true,false", "taken, timed out, refused: \(report)")
        #expect(report["written"] == "A:It timed out." && report["settled"] == "told It timed out.", "\(report)")
    }

    @Test func theLastLooksMustBothFindTheBoxEmpty() throws {
        let report = try ControllerOffMainChild.run("agent-late-write")
        #expect(report["bothEmpty"] == "taken", "\(report)")
        #expect(report["firstUnreadable"] == "notNow" && report["firstWithWords"] == "notNow", "the user's words are written over: \(report)")
        #expect(report["lastUnreadable"] == "notNow" && report["lastWithWords"] == "notNow", "\(report)")
        #expect(report["broughtInFront"] == "notNow", "what is typed in Slack while the box is read behind is written over: \(report)")
        #expect(report["typedElsewhere"] == "taken", "\(report)")
    }

    @Test func aBoxThatChangesWhileTheTranscriptIsAskedIsNotWrittenTo() throws {
        let report = try ControllerOffMainChild.run("agent-late-write")
        #expect(report["staysInItsChat"] == "taken", "\(report)")
        for changed in ["otherChatMeanwhile", "secureMeanwhile", "wordsMeanwhile"] {
            #expect(report[changed] == "notNow", "the result goes to somebody else or over the user's words (\(changed)): \(report)")
        }
    }

    @Test func aSelectionNoTextCanHaveIsNotRead() throws {
        let report = try ControllerOffMainChild.run("agent-late-write")
        #expect(report["selections"] == "3..<5,none,none,none", "\(report)")
    }

    @Test func aFailedTaskPutsNothing() throws {
        let report = try ControllerOffMainChild.run("agent-failed")
        #expect(report["listed"] == "none", "\(report)")
        #expect(report["outcome"] == "notKept" && report["written"] == "" && report["watching"] == "false", "\(report)")
    }

    @Test func aBackgroundTaskStartsOutsideTheHomeFolder() throws {
        let report = try ControllerOffMainChild.run("agent-folder")
        #expect(report["started"] == "9b90f24f" && report["askedForTrust"] == "", "\(report)")
    }

    @Test func aFolderNotTrustedYetIsAskedAboutInTerminal() throws {
        let report = try ControllerOffMainChild.run("agent-untrusted")
        #expect(report["started"] == "failed" && report["askedForTrust"] == "Agent", "\(report)")
    }
}

enum AgentReturnHarness {
    static let swift = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import Foundation
    import UserNotifications

    final class AgentBoxes: @unchecked Sendable {
        struct Box { var place: FieldPlace, pane: AgentPane, text = "", caret = 0, movesIgnored = 0 }
        private let lock = NSLock()
        private var boxes: [String: Box] = [:]
        private var focus: String?
        private var focusOnceMoved: String?
        private var onceMoved: (@Sendable () -> Void)?
        private var onceMeasured: (@Sendable () -> Void)?
        private var moved = 0
        private var writes: [String] = []
        private var mainReads = 0
        private var typed = ""
        private var typedAtLast: (text: String, then: @Sendable () -> Void)?
        private var pastedBeforeLast: String?
        private var showsNothing = false
        private var readsSlowly = false

        func set(_ name: String, _ place: FieldPlace, in pane: AgentPane? = nil, text: String = "") {
            let chat = AgentPane.chat(place.label == "Message Ann" ? "D024BE91L" : "C024BE91L", in: "T024BE7LD")
            lock.withLock { boxes[name] = Box(place: place, pane: pane ?? chat, text: text) }
        }
        func readSlowly() { lock.withLock { readsSlowly = true } }
        func showNothing() { lock.withLock { showsNothing = true } }
        func remove(_ name: String) { lock.withLock { boxes[name] = nil } }
        func focus(_ name: String?) { lock.withLock { focus = name } }
        func focusOnceCaretMoves(_ name: String) { lock.withLock { focusOnceMoved = name } }
        func onceCaretMoves(_ then: @escaping @Sendable () -> Void) { lock.withLock { onceMoved = then } }
        func onceMeasured(_ then: @escaping @Sendable () -> Void) { lock.withLock { onceMeasured = then } }
        var moves: Int { lock.withLock { moved } }
        func typeOnceFilled(_ text: String) { lock.withLock { typed = text } }
        func typeAfterNextText(_ text: String, then: @escaping @Sendable () -> Void) { lock.withLock { typedAtLast = (text, then) } }
        func pasteBeforeNextText(_ text: String) { lock.withLock { pastedBeforeLast = text } }
        func caret(_ name: String) -> Int { lock.withLock { boxes[name]?.caret ?? -1 } }
        func text(_ name: String) -> String { lock.withLock { boxes[name]?.text ?? "none" } }
        var written: String { lock.withLock { writes.joined(separator: ",") } }
        var onMain: Int { lock.withLock { mainReads } }
        var focused: FieldIdentity? { lock.withLock { focus.map { FieldIdentity(element: $0 as CFString) } } }

        func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
            if !Thread.isMainThread, lock.withLock({ readsSlowly }) { Thread.sleep(forTimeInterval: 0.05) }
            return lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let box = boxes[field.element as? String ?? ""] else { return nil }
                return AgentField(app: app, place: box.place, pane: box.pane, text: box.text, inFront: inFront, selected: box.caret..<box.caret)
            }
        }

        func lastText(_ field: FieldIdentity) -> String? {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let name = field.element as? String else { return nil }
                if let pasted = pastedBeforeLast { boxes[name]?.text = pasted }
                pastedBeforeLast = nil
                guard let box = boxes[name] else { return nil }
                if let next = typedAtLast {
                    boxes[name]?.text = next.text
                    typedAtLast = nil
                    next.then()
                }
                return box.text
            }
        }

        func write(_ text: String, _ field: FieldIdentity) -> Bool {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let name = field.element as? String, boxes[name] != nil else { return false }
                guard !showsNothing else {
                    writes.append(name + ":" + text)
                    return true
                }
                boxes[name]?.text = typed + text.replacingOccurrences(of: "\u{2028}", with: "\n")
                boxes[name]?.caret = typed.utf16.count
                boxes[name]?.movesIgnored = 1
                writes.append(name + ":" + text)
                return true
            }
        }

        func end(_ told: Int) -> Int {
            let then = lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                defer { onceMeasured = nil }
                return onceMeasured
            }
            then?()
            return told
        }

        func moveCaret(_ field: FieldIdentity, to offset: Int) {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                moved += 1
                guard let name = field.element as? String, let ignored = boxes[name]?.movesIgnored else { return }
                focus = focusOnceMoved ?? focus
                onceMoved?()
                onceMoved = nil
                if ignored > 0 { boxes[name]?.movesIgnored = ignored - 1 } else { boxes[name]?.caret = offset }
            }
        }
    }

    @MainActor
    enum AgentReturnRound {
        static let slack = "com.tinyspeck.slackmacgap"
        nonisolated static let ann = FieldPlace(window: "Ann (DM) - Team - Slack", label: "Message Ann")
        static let general = FieldPlace(window: "general (Channel) - Team - Slack", label: "Message #general")
        static let boxes = AgentBoxes()
        static var front: String? = slack
        static let keeper = AgentReturnKeeper()
        static var filled = 0
        static var settled = ""
        static var changes: [String] = []
        static let lastUse = Locked<TimeInterval>(initialState: 60)
        static var sinceLastUse: TimeInterval {
            get { lastUse.withLock { $0 } }
            set { lastUse.withLock { $0 = newValue } }
        }
        static var later: TimeInterval = 0
        static let pressed = Locked(initialState: false)
        nonisolated static let lastPress = Locked<TimeInterval>(initialState: -.infinity)
        static var inserting = false

        static func say(_ key: String, _ value: Any) {
            print("REPORT \(key)=\(value)")
            fflush(stdout)
        }

        static func wait(_ work: @escaping @MainActor () async -> Void) {
            var done = false
            Task { @MainActor in
                await work()
                done = true
            }
            let deadline = Date().addingTimeInterval(10)
            while !done, Date() < deadline { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002)) }
            if !done { say("timedOut", true) }
        }

        static func start(refusing refused: String) {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let claude = home.appendingPathComponent("fake-claude")
            let script = """
                #!/bin/sh
                case "$(pwd)" in
                \(refused)) echo "Workspace not trusted. Start this from a project directory." >&2; exit 1 ;;
                esac
                echo "backgrounded · 9b90f24f"
                """
            guard FileManager.default.createFile(atPath: claude.path, contents: Data(script.utf8), attributes: [.posixPermissions: 0o700])
            else { return say("script", "none") }
            let asked = Locked(initialState: "")
            var folder = AgentFolder(url: AgentFolder.own.url)
            folder.askForTrust = { _, directory in asked.withLock { $0 = URL(fileURLWithPath: directory).lastPathComponent } }
            wait { [folder] in
                let output = try? await folder.start(claude.path, "say ok")
                say("started", output.flatMap(ClaudeAgents.startedID) ?? "failed")
            }
            say("askedForTrust", asked.withLock { $0 })
        }

        static func run(_ way: String) {
            if way.hasPrefix("agent-monitor") { return AgentMonitorRound.run(way) }
            if way == "agent-result" { return AgentResultRound.run() }
            if way == "agent-folder" { return start(refusing: "*/" + FileManager.default.homeDirectoryForCurrentUser.lastPathComponent) }
            if way == "agent-untrusted" { return start(refusing: "*") }
            let (boxes, pressed, lastUse, lastPress) = (boxes, pressed, lastUse, lastPress)
            keeper.interval = way == "agent-expired" ? 0.05 : 60
            let boxesSettle = ["agent-address-ahead", "agent-left-opening", "agent-quick"].contains { way.hasPrefix($0) }
            keeper.boxes = AgentBoxesSeen(settling: boxesSettle ? 0.4 : 0)
            keeper.readers = AgentFieldReaders(focused: { _ in boxes.focused }, read: { boxes.read($0, app: $1, inFront: $2) },
                                               text: { boxes.lastText($0) }, write: { boxes.write($0, $1) },
                                               end: { boxes.end($1) }, moveCaret: { boxes.moveCaret($0, to: $1) }, frontmost: { front },
                                               composing: { false }, insertsOnReturn: { inserting }, secureInput: { false },
                                               usedWithin: { seconds in pressed.withLock { $0 } || lastUse.withLock { $0 < seconds } },
                                               pressedWithin: { seconds in
                                                   lastPress.withLock { ProcessInfo.processInfo.systemUptime - $0 < seconds }
                                               },
                                               now: { Date().addingTimeInterval(later) }, filled: { filled += 1 })
            keeper.settled = { id, notPutIn in if id == "task" { settled = notPutIn.map { "told " + $0 } ?? "in" } }
            _ = NotificationCenter.default.addObserver(forName: .allInOneIMEAgentReturnsChanged, object: keeper, queue: .main) { _ in
                MainActor.assumeIsolated { changes.append(listed) }
            }
            boxes.set("A", ann)
            boxes.focus("A")
            guard let place = AgentPlace(app: slack, place: ann, pane: .chat("D024BE91L", in: "T024BE7LD")) else { return say("place", "none") }
            let field = FieldIdentity(element: "A" as CFString)
            if way == "agent-quick" {
                sinceLastUse = 0.05
                keeper.typed(36)
            }
            let typedIn = TypedIn(identity: field, pane: place.pane)
            if way.hasPrefix("agent-quick") { return keeper.keep(place, typedIn: typedIn).map { quick($0, way) } ?? say("kept", false) }
            if way == "agent-started-first" { return startedFirst(place, typedIn) }
            if way == "agent-thread" { return elsewhereInSlack(place, field) }
            if way == "agent-search" { return search(place, field) }
            if way == "agent-switched-chat" { return switchedChat(place, typedIn) }
            keeper.began("task", at: place, in: field)
            say("listedAtFirst", listed)
            wait { await keeper.look() }
            switch way {
            case "agent-behind": behind()
            case "agent-typing-elsewhere": typingElsewhere()
            case "agent-let-go-at-last", "agent-overtaken-at-last": overtaken(isLetGo: way == "agent-let-go-at-last")
            case "agent-box-filled-while-asked":
                let boxes = boxes
                keeper.asksIfTheLastWord = { _ in {
                    boxes.set("A", ann, text: "my own words")
                    return true
                } }
                end()
                say("written", boxes.written)
                say("text", boxes.text("A"))
            case "agent-lines": lines()
            case "agent-other-chat": otherChat()
            case "agent-address-ahead": addressAhead()
            case "agent-left-opening": leftWhileOpening()
            case "agent-typed-at-once":
                boxes.typeOnceFilled("x")
                end()
                say("text", boxes.text("A"))
                say("caret", boxes.caret("A"))
            case "agent-own-text":
                boxes.set("A", ann, text: "my own words")
                end()
                say("written", boxes.written)
            case "agent-late-note": lateNote()
            case "agent-late-key": lateKey { keeper.typed(0) }
            case "agent-taken-at-tap": lateKey { keeper.typed(nil) }
            case "agent-inserted-by-return":
                lateKey {
                    inserting = true
                    keeper.typed(36)
                    inserting = false
                }
            case "agent-late-write": lateWrite()
            case "agent-sent-at-once": sentAtOnce()
            case "agent-not-shown": notShown()
            case "agent-busy": busy()
            case "agent-kept-draft": keptDraft()
            case "agent-elsewhere":
                boxes.set("G", general)
                boxes.focus("G")
                end()
                say("written", boxes.written)
                say("caret", boxes.caret("A"))
            case "agent-hidden", "agent-hidden-not-shown": hidden(shown: way == "agent-hidden")
            case "agent-key-not-counted": keyNotCountedYet()
            case "agent-expired": expired()
            case "agent-focus-moves":
                boxes.set("G", general)
                boxes.focusOnceCaretMoves("G")
                end()
                say("written", boxes.written)
                say("caret", boxes.caret("A"))
            case "agent-focus-untold": focusUntold()
            case "agent-caret-moved", "agent-caret-moved-on-coming-back": caretMoved(onComingBack: way != "agent-caret-moved")
            case "agent-caret-moved-meanwhile", "agent-focus-moved-meanwhile":
                let boxes = boxes
                boxes.onceMeasured { way == "agent-caret-moved-meanwhile" ? pressNow() : boxes.focus("G") }
                end()
                say("written", boxes.written)
                say("moves", boxes.moves)
            case "agent-types-at-last", "agent-types-at-last-unseen": typesAtLast(seen: way == "agent-types-at-last")
            default:
                end(succeeded: false)
                say("written", boxes.written)
            }
            sayRest()
        }

        static func sayRest() {
            say("onMain", boxes.onMain)
            say("filled", filled)
            say("settled", settled)
            say("watching", keeper.isWatching)
            say("listed", listed)
            say("changes", changes.joined(separator: ","))
        }

        static var listed: String { keeper.shown["task"].map { "\($0.stage)" } ?? "none" }

        static func end(_ reply: String = "It timed out.", succeeded: Bool = true) {
            wait { say("outcome", await keeper.ended("task", reply: reply, succeeded: succeeded)) }
        }

        static func lateNote() {
            front = "com.apple.Safari"
            var left = false
            Task { @MainActor in
                await keeper.left(slack)
                left = true
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            boxes.set("A", ann, text: "my own note")
            while !left { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01)) }
            boxes.set("A", ann)
            end()
            say("written", boxes.written)
        }

        static func startedFirst(_ place: AgentPlace, _ typedIn: TypedIn) {
            boxes.readSlowly()
            keeper.keep(place, typedIn: typedIn)?("task")
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            end()
            say("written", boxes.written)
        }

        static func lastLooks() {
            for (name, first, last) in [("bothEmpty", "", ""), ("firstUnreadable", nil, ""), ("firstWithWords", "my own words", ""),
                                        ("lastUnreadable", "", nil), ("lastWithWords", "", "my own words")] as [(String, String?, String?)] {
                let seen = AgentField(app: slack, place: ann, text: "", inFront: true)
                let now = AgentField(app: slack, place: ann, text: first, inFront: true)
                let access = AgentFieldReaders(read: { _, _, _ in now },
                                               text: { _ in last }, write: { _, _ in true }, usedWithin: { _ in false })
                wait { say(name, await access.writeIfFree("It timed out.", FieldIdentity(element: "A" as CFString), asSeen: seen, at: 0)) }
            }
            let behind = AgentField(app: slack, place: ann, text: "", inFront: false)
            for (name, comesInFront) in [("typedElsewhere", false), ("broughtInFront", true)] {
                let isInFront = Locked(initialState: false)
                let access = AgentFieldReaders(read: { _, _, _ in behind }, text: { _ in
                    isInFront.withLock { $0 = comesInFront }
                    return ""
                }, write: { _, _ in true }, frontmost: { isInFront.withLock { $0 } ? slack : "com.apple.Safari" }, usedWithin: { _ in true })
                wait { say(name, await access.writeIfFree("It timed out.", FieldIdentity(element: "A" as CFString), asSeen: behind, at: 0)) }
            }
            looksAfterTheTranscript()
            let ranges = [CFRange(location: 3, length: 2), CFRange(location: -1, length: 2), CFRange(location: 3, length: -1),
                          CFRange(location: .max, length: 1)]
            say("selections", ranges.map { range in AgentFieldAccess.selected(from: range).map { "\($0)" } ?? "none" }.joined(separator: ","))
        }

        static func looksAfterTheTranscript() {
            func field(_ chat: String, text: String = "", secure: Bool = false) -> AgentField {
                AgentField(app: slack, place: ann, pane: .chat(chat, in: "T024BE7LD"), text: text, secure: secure, inFront: true)
            }
            let seen = field("D024BE91L")
            for (name, then) in [("staysInItsChat", seen), ("otherChatMeanwhile", field("D024BE92M")), ("secureMeanwhile", field("D024BE91L", secure: true)),
                                 ("wordsMeanwhile", field("D024BE91L", text: "my own words"))] {
                let now = Locked(initialState: seen)
                let access = AgentFieldReaders(read: { _, _, _ in now.withLock { $0 } }, text: { _ in "" }, write: { _, _ in true }, usedWithin: { _ in false })
                wait {
                    say(name, await access.writeIfFree("It timed out.", FieldIdentity(element: "A" as CFString), asSeen: seen, at: 0, asking: {
                        now.withLock { $0 = then }
                        return true
                    }))
                }
            }
        }

        static func lateWrite() {
            let answers: [AXError] = [.success, .cannotComplete, .failure]
            say("mayHaveTaken", answers.map { "\(AgentFieldAccess.mayHaveTaken($0))" }.joined(separator: ","))
            lastLooks()
            boxes.showNothing()
            end()
            keeper.typed(36)
            wait { await keeper.look() }
            say("written", boxes.written)
        }

        static func lateKey(_ press: () -> Void) {
            sinceLastUse = 0.1
            press()
            wait { await keeper.look() }
            front = "com.apple.Safari"
            wait { await keeper.left(slack) }
            end()
            say("written", boxes.written)
            front = slack
            sinceLastUse = 60
            wait { await keeper.look() }
            say("back", boxes.written)
        }

        static func sentAtOnce() {
            end()
            keeper.typed(36)
            boxes.set("A", ann)
            wait { await keeper.look() }
            wait { await keeper.look() }
            say("written", boxes.written)
        }

        static func notShown() {
            boxes.showNothing()
            front = "com.apple.Safari"
            end()
            say("written", boxes.written)
            front = slack
            wait { await keeper.look() }
            wait { await keeper.look() }
            say("back", boxes.written)
        }

        static func busy() {
            sinceLastUse = 0.1
            var outcome: AgentReturnKeeper.Outcome?
            Task { @MainActor in outcome = await keeper.ended("task", reply: "It timed out.", succeeded: true) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            say("whileTyping", boxes.written)
            sinceLastUse = 60
            wait { while outcome == nil { try? await Task.sleep(for: .milliseconds(20)) } }
            say("outcome", outcome.map { "\($0)" } ?? "none")
            say("written", boxes.written)
        }

        static func expired() {
            boxes.set("A", ann, text: "my own words")
            end()
            front = "com.apple.Safari"
            later = 25 * 3600
            wait { while settled.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            say("aDayLater", settled)
        }

        static func typesAtLast(seen: Bool) {
            let pressed = pressed
            if seen {
                boxes.typeAfterNextText("my own words") { pressed.withLock { $0 = true } }
            } else {
                boxes.pasteBeforeNextText("my own words")
            }
            end()
            say("written", boxes.written)
            say("text", boxes.text("A"))
            pressed.withLock { $0 = false }
            boxes.set("A", ann)
            wait { await keeper.look() }
            say("back", boxes.written)
        }

        static func focusUntold() {
            front = "com.apple.Safari"
            boxes.focus(nil)
            end()
            say("behind", boxes.caret("A"))
            pressNow()
            front = slack
            boxes.focus("A")
            wait { await keeper.look() }
            say("back", boxes.caret("A"))
        }

        nonisolated static func pressNow() { lastPress.withLock { $0 = ProcessInfo.processInfo.systemUptime } }

        static func caretMoved(onComingBack: Bool) {
            if onComingBack {
                front = "com.apple.Safari"
                boxes.focus(nil)
            }
            boxes.onceCaretMoves { pressNow() }
            end()
            if onComingBack {
                front = slack
                boxes.focus("A")
                wait { await keeper.look() }
            }
            say("written", boxes.written)
            say("caret", boxes.caret("A"))
            wait { await keeper.look() }
            say("later", boxes.caret("A"))
        }

        static func switchedChat(_ place: AgentPlace, _ typedIn: TypedIn) {
            boxes.set("A", general)
            keeper.keep(place, typedIn: typedIn)?("task")
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            say("listed", listed)
            end()
            say("written", boxes.written)
            boxes.set("A", ann)
            wait { await keeper.look() }
            say("back", boxes.written)
            say("watching", keeper.isWatching)
        }

        static func keyNotCountedYet() {
            let readers = AgentFieldReaders()
            func held() -> String {
                ((readers.usedWithin(0.4) ? ["used"] : []) + (readers.pressedWithin(0.4) ? ["pressed"] : [])).joined(separator: " ")
            }
            RecentInput.shared.seen(.key)
            say("justAfterIt", held())
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            say("later", held())
        }

        static func hidden(shown isShown: Bool) {
            guard case let .hidden(_, _, shown?) = Egress.check(["is ann@example.com right"], to: .handOffThatComesBack,
                                                                settings: RedactionSettings(enabled: true)) else { return say("hidden", "none") }
            AgentSpots.shared.keep(shown, hiddenFrom: "task")
            if !isShown { boxes.showNothing() }
            end("Ask [EMAIL_1].")
            if !isShown {
                wait { await keeper.look() }
                wait { await keeper.look() }
            }
            say("written", boxes.written)
        }

        static let thread = AgentPane.thread("C024BE91L-1766690000.000100", in: "T024BE7LD")

        static func search(_ place: AgentPlace, _ field: FieldIdentity) {
            OffMain.make()
            let told = FieldRead(field: field, told: true, place: place.place)
            func isKept(typedIn pane: AgentPane) -> Bool {
                DraftKeeper.shared.readers.fieldIdentity = { _ in told }
                DraftKeeper.shared.readers.pane = { _, _ in pane }
                DraftKeeper.shared.typedIn(by: OffMain.controller)
                OffMain.pump(5) { DraftKeeper.shared.elementTypedIn(by: OffMain.controller) != nil }
                return AgentReturnKeeper().keep(place, typedBy: OffMain.controller) != nil
            }
            say("untold", keeper.keep(place, typedBy: nil) != nil)
            say("chat", isKept(typedIn: place.pane))
            say("thread", isKept(typedIn: thread))
            say("search", isKept(typedIn: .unknown))
            end()
            say("written", boxes.written)
            sayRest()
        }

        static func elsewhereInSlack(_ place: AgentPlace, _ field: FieldIdentity) {
            boxes.set("A", ann, in: thread)
            keeper.keep(place, typedIn: TypedIn(identity: field, pane: thread))?("task")
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            boxes.remove("A")
            boxes.set("M", ann)
            boxes.set("G", ann, in: .thread("C024BE91L-1766690000.000200", in: "T024BE7LD"))
            boxes.focus("G")
            end()
            say("inOtherThread", boxes.written)
            boxes.set("B", ann, in: thread)
            boxes.focus("B")
            wait { await keeper.look() }
            say("back", boxes.written)
            sayRest()
        }

        static func quick(_ started: @Sendable (String) -> Void, _ way: String) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            keeper.typed(36)
            if way == "agent-quick-key" { keeper.typed(0) }
            if way == "agent-quick-note" { boxes.set("A", ann, text: "my own note") }
            front = "com.apple.Safari"
            wait { await keeper.left(slack) }
            boxes.set("A", ann)
            started("task")
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            end()
            say("written", boxes.written)
            front = slack
            wait { await keeper.look() }
            say("cleared", boxes.written)
            say("onMain", boxes.onMain)
        }

        static func behind() {
            front = "com.apple.Safari"
            end()
            say("written", boxes.written)
            front = slack
            wait { await keeper.look() }
            say("afterReturn", boxes.written)
            say("caret", boxes.caret("A"))
        }

        static func typingElsewhere() {
            front = "com.apple.Safari"
            pressed.withLock { $0 = true }
            end()
            say("written", boxes.written)
            pressed.withLock { $0 = false }
        }

        static func overtaken(isLetGo: Bool) {
            let (asked, answered) = (Locked(initialState: false), Locked(initialState: false))
            var overtaken = ""
            keeper.overtaken = { overtaken += $0 }
            keeper.asksIfTheLastWord = { _ in {
                asked.withLock { $0 = true }
                return isLetGo || !answered.withLock { $0 }
            } }
            boxes.typeAfterNextText("") {
                answered.withLock { $0 = true }
                if isLetGo { DispatchQueue.main.sync { MainActor.assumeIsolated { keeper.letGo("task") } } } else { Thread.sleep(forTimeInterval: AgentFieldReaders.answerStaysTrue + 0.1) }
            }
            end()
            say("asked", asked.withLock { $0 })
            say("overtaken", overtaken)
            say("written", boxes.written)
        }

        static func lines() {
            end("one\ntwo\r\n\nthree")
            say("written", boxes.written.replacingOccurrences(of: "\u{2028}", with: "<2028>"))
        }

        static func addressAhead() {
            boxes.set("A", ann, in: .chat("D024BE91M", in: "T024BE7LD"))
            end()
            boxes.set("A", ann)
            wait { await keeper.look() }
            say("atOnce", boxes.written)
            wait { while boxes.written.isEmpty { try? await Task.sleep(for: .milliseconds(20)) } }
            say("onceOpen", boxes.written)
        }

        static func leftWhileOpening() {
            front = "com.apple.Safari"
            wait { await keeper.left(slack) }
            end()
            say("behind", boxes.written)
            front = slack
            wait {
                while boxes.written.isEmpty {
                    await keeper.look()
                    try? await Task.sleep(for: .milliseconds(20))
                }
            }
            say("back", boxes.written)
        }

        static func keptDraft() {
            guard let controller = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { return say("controller", "none") }
            let (slackProcess, drafts) = (pid_t(501), DraftKeeper.shared)
            drafts.readers.frontmostProcess = { slackProcess }
            keeper.readers.composing = AgentFieldReaders().composing
            func keep(in process: pid_t) {
                let field = FieldIdentity(element: "A" as CFString, process: process)
                drafts.keep(for: controller, element: TypedIn(identity: field), caret: nil)
            }
            keep(in: slackProcess)
            end()
            wait { await keeper.look() }
            say("whileKept", boxes.written)
            keep(in: slackProcess + 1)
            wait { await keeper.look() }
            wait { await keeper.look() }
            say("keptInAnotherApp", boxes.written)
            drafts.forget()
        }

        static func otherChat() {
            boxes.remove("A")
            boxes.set("G", general)
            boxes.focus("G")
            end()
            say("inOtherChat", boxes.written)
            say("listedInOtherChat", listed)
            boxes.set("B", ann)
            boxes.focus("B")
            wait { await keeper.look() }
            say("back", boxes.written)
            say("caret", boxes.caret("B"))
        }
    }
    """#
}
