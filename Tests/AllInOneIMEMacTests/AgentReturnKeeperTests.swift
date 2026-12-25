import Foundation
import Testing

@Suite(.serialized)
struct AgentReturnKeeperTests {
    @Test func theResultIsPutInItsBoxWhileAnotherAppIsInFront() throws {
        let report = try ControllerOffMainChild.run("agent-behind")
        #expect(report["outcome"] == "put" && report["written"] == "A:It timed out.", "\(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
        #expect(report["afterReturn"] == "A:It timed out.", "written again on coming back: \(report)")
        #expect(report["filled"] == "0", "the input method was told of a box that wasn't in front: \(report)")
        #expect(report["watching"] == "false", "still watching with nothing left to put: \(report)")
        #expect(report["caret"] == "13", "what is typed next goes in front of the result: \(report)")
    }

    @Test func inAnotherChatItWaitsUntilTheUserIsBack() throws {
        let report = try ControllerOffMainChild.run("agent-other-chat")
        #expect(report["outcome"] == "waiting" && report["inOtherChat"] == "", "\(report)")
        #expect(report["back"] == "B:It timed out.", "the chat's new box isn't the element it was asked in: \(report)")
        #expect(report["filled"] == "1", "the input method wasn't told that the box in front has text now: \(report)")
        #expect(report["caret"] == "13", "what is typed next goes in front of the result: \(report)")
    }

    @Test func whatIsTypedWhileTheResultComesInKeepsItsCaret() throws {
        let report = try ControllerOffMainChild.run("agent-typed-at-once")
        #expect(report["outcome"] == "put" && report["text"] == "xIt timed out." && report["caret"] == "1", "\(report)")
        #expect(report["onMain"] == "0", "Accessibility asked on the main thread: \(report)")
    }

    @Test func whatTheUserWroteStays() throws {
        let report = try ControllerOffMainChild.run("agent-own-text")
        #expect(report["outcome"] == "waiting" && report["written"] == "" && report["filled"] == "0", "\(report)")
    }

    @Test func leavingRightAfterAskingStillGetsTheResultFromBehind() throws {
        let report = try ControllerOffMainChild.run("agent-quick")
        #expect(report["outcome"] == "put" && report["written"] == "A:It timed out.", "\(report)")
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

    @Test func aFailedTaskPutsNothing() throws {
        let report = try ControllerOffMainChild.run("agent-failed")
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

    final class AgentBoxes: @unchecked Sendable {
        struct Box { var place: FieldPlace, text = "", caret = 0, movesIgnored = 0 }
        private let lock = NSLock()
        private var boxes: [String: Box] = [:]
        private var focus: String?
        private var writes: [String] = []
        private var mainReads = 0
        private var typed = ""

        func set(_ name: String, _ place: FieldPlace, text: String = "") { lock.withLock { boxes[name] = Box(place: place, text: text) } }
        func remove(_ name: String) { lock.withLock { boxes[name] = nil } }
        func focus(_ name: String?) { lock.withLock { focus = name } }
        func typeOnceFilled(_ text: String) { lock.withLock { typed = text } }
        func caret(_ name: String) -> Int { lock.withLock { boxes[name]?.caret ?? -1 } }
        func text(_ name: String) -> String { lock.withLock { boxes[name]?.text ?? "none" } }
        var written: String { lock.withLock { writes.joined(separator: ",") } }
        var onMain: Int { lock.withLock { mainReads } }
        var focused: FieldIdentity? { lock.withLock { focus.map { FieldIdentity(element: $0 as CFString) } } }

        func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let box = boxes[field.element as? String ?? ""] else { return nil }
                return AgentField(app: app, place: box.place, text: box.text, inFront: inFront, selected: box.caret..<box.caret)
            }
        }

        func write(_ text: String, _ field: FieldIdentity) -> Bool {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let name = field.element as? String, boxes[name] != nil else { return false }
                boxes[name]?.text = typed + text
                boxes[name]?.caret = typed.utf16.count
                boxes[name]?.movesIgnored = 1
                writes.append(name + ":" + text)
                return true
            }
        }

        func moveCaret(_ field: FieldIdentity, to offset: Int) {
            lock.withLock {
                if Thread.isMainThread { mainReads += 1 }
                guard let name = field.element as? String, let ignored = boxes[name]?.movesIgnored else { return }
                if ignored > 0 { boxes[name]?.movesIgnored = ignored - 1 } else { boxes[name]?.caret = offset }
            }
        }
    }

    @MainActor
    enum AgentReturnRound {
        static let slack = "com.tinyspeck.slackmacgap"
        static let ann = FieldPlace(window: "Ann (DM) - Team - Slack", label: "Message Ann")
        static let general = FieldPlace(window: "general (Channel) - Team - Slack", label: "Message #general")
        static let boxes = AgentBoxes()
        static var front: String? = slack
        static let keeper = AgentReturnKeeper()
        static var filled = 0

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
            if way == "agent-folder" { return start(refusing: "*/" + FileManager.default.homeDirectoryForCurrentUser.lastPathComponent) }
            if way == "agent-untrusted" { return start(refusing: "*") }
            let boxes = boxes
            keeper.interval = 60
            keeper.readers = AgentFieldReaders(focused: { _ in boxes.focused }, read: { boxes.read($0, app: $1, inFront: $2) },
                                               write: { text, field, _ in boxes.write(text, field) },
                                               moveCaret: { boxes.moveCaret($0, to: $1) }, frontmost: { front },
                                               composing: { false }, secureInput: { false }, filled: { filled += 1 })
            boxes.set("A", ann)
            boxes.focus("A")
            guard let place = AgentPlace(app: slack, place: ann) else { return say("place", "none") }
            let field = FieldIdentity(element: "A" as CFString)
            if way.hasPrefix("agent-quick") { return quick(keeper.keep(place, in: field), way) }
            keeper.began("task", at: place, in: field)
            wait { await keeper.look() }
            switch way {
            case "agent-behind": behind()
            case "agent-other-chat": otherChat()
            case "agent-typed-at-once":
                boxes.typeOnceFilled("x")
                end()
                say("text", boxes.text("A"))
                say("caret", boxes.caret("A"))
            case "agent-own-text":
                boxes.set("A", ann, text: "my own words")
                end()
                say("written", boxes.written)
            default:
                end(succeeded: false)
                say("written", boxes.written)
            }
            say("onMain", boxes.onMain)
            say("filled", filled)
            say("watching", keeper.isWatching)
        }

        static func end(succeeded: Bool = true) {
            wait { say("outcome", await keeper.ended("task", reply: "It timed out.", succeeded: succeeded)) }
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

        static func otherChat() {
            boxes.remove("A")
            boxes.set("G", general)
            boxes.focus("G")
            end()
            say("inOtherChat", boxes.written)
            boxes.set("B", ann)
            boxes.focus("B")
            wait { await keeper.look() }
            say("back", boxes.written)
            say("caret", boxes.caret("B"))
        }
    }
    """#
}
