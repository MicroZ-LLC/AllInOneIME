import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

enum ChatRepairTrees {
    typealias Trees = ChatTrees

    static func listUnderAField(role: String, page: Bool) -> FixtureTree {
        var built = Trees.Built()
        built.add(0, "AXWindow/AXStandardWindow (0,0,300,800)", title: "Example window")
        built.add(1, page ? "AXWebArea (0,0,300,800)" : "AXGroup (0,0,300,800)")
        built.add(2, "AXGroup (0,0,300,800)")
        built.add(3, page ? "AXList (0,60,300,740)" : "AXTable (0,60,300,740)")
        for index in 0..<4 {
            Trees.nativeRow("Elsewhere chat \(index)", x: 0, y: 60 + index * 40, width: 300, depth: 4, to: &built)
        }
        Trees.field(&built, 3, y: 10, x: 10, width: 280, role: role)
        return built.tree
    }

    static func scrolledUp(rowsUnderTheField: Int) -> FixtureTree {
        var built = Trees.Built()
        built.add(0, "AXWindow/AXStandardWindow (0,0,800,800)", title: "Example window")
        built.add(1, "AXGroup (200,0,600,800)")
        built.add(2, "AXTable (200,40,600,640)")
        for index in 0..<6 {
            let y = 710 + (index - 6 + rowsUnderTheField) * 40 + 20
            Trees.nativeRow("Pane words \(index)", x: 200, y: y, width: 600, depth: 3, to: &built)
        }
        Trees.field(&built, 2)
        return built.tree
    }

    struct Thread {
        var name: String
        var said: [Trees.Said]
        var hasBox = true
        var caret = false
        var picture = false
    }

    static func threads(_ threads: [Thread]) -> FixtureTree {
        var built = Trees.Built()
        Trees.page(&built)
        Trees.sidebar(&built)
        built.add(2, "AXGroup/AXApplicationDialog (200,0,600,800)")
        built.add(3, "AXList/AXContentList (200,40,600,740)")
        var y = 50
        for thread in threads {
            built.add(4, "AXGroup (200,\(y),600,30)")
            built.add(5, "AXStaticText (210,\(y),300,20)", value: "Heading \(thread.name)")
            y += 30
            for said in thread.said {
                if thread.picture {
                    built.add(4, "AXGroup id=\(said.id ?? "") (200,\(y),600,40)")
                    built.add(5, "AXImage (210,\(y),100,40)", title: "Example picture")
                } else {
                    Trees.row(said, 4, y: y, to: &built)
                }
                y += 40
            }
            if thread.hasBox {
                built.add(4, "AXGroup (200,\(y),600,40)")
                built.add(5, "AXGroup (200,\(y),600,40)")
                Trees.field(&built, 6, y: y, focused: thread.caret)
                y += 40
            }
        }
        return built.tree
    }

    static func thread(_ name: String, _ first: Int, ids: Bool = true) -> [Trees.Said] {
        (0..<2).map { Trees.Said(ids ? Trees.slackID(first + $0, "threads-list") : nil, "Ann Example", "10:0\($0) AM", "\(name) words \($0)") }
    }

    struct Composer {
        var app: String
        var messages: [Trees.Said]
        var files: [String] = []
        var fileIDs: [String?] = []
        var edited: Int?
    }

    static func chat(_ composer: Composer) -> FixtureTree {
        var built = Trees.Built()
        Trees.page(&built)
        Trees.sidebar(&built)
        built.add(2, "AXGroup/AXApplicationDialog (200,0,600,800)")
        built.add(3, "AXList (200,40,600,560)")
        for (index, said) in composer.messages.enumerated() {
            let y = 60 + index * 40
            guard composer.edited == index else {
                Trees.row(said, 4, y: y, to: &built)
                continue
            }
            built.add(4, "AXGroup id=\(said.id ?? "") (200,\(y),600,40)")
            built.add(5, "AXButton (200,\(y),90,20)", title: said.sender)
            built.add(5, "AXStaticText (300,\(y),60,20)", value: said.clock)
            built.add(5, "AXGroup (200,\(y + 20),600,20)")
            built.add(6, "AXTextArea (200,\(y + 20),500,20)", value: "Unsaved example words")
            built.add(7, "AXStaticText (200,\(y + 20),500,20)", value: "Unsaved example words")
            built.add(5, "AXButton (700,\(y + 20),50,20)", title: "Cancel")
            built.add(5, "AXButton (750,\(y + 20),50,20)", title: "Save")
        }
        built.add(3, "AXGroup (200,620,600,140)")
        if !composer.files.isEmpty {
            built.add(4, "AXList (200,620,600,80)")
            for (index, name) in composer.files.enumerated() {
                let id = index < composer.fileIDs.count ? composer.fileIDs[index].map { " id=\($0)" } ?? "" : ""
                built.add(5, "AXGroup\(id) (\(200 + index * 100),620,100,80)")
                built.add(6, "AXStaticText (\(200 + index * 100),680,100,20)", value: name)
            }
        }
        Trees.field(&built, 4)
        return built.tree
    }

    static func said(in app: String, _ count: Int = 3) -> [Trees.Said] {
        (0..<count).map {
            Trees.Said(app == Trees.slack ? Trees.slackID($0) : Trees.discordID($0), "Ann Example", "10:0\($0) AM", "Example words \($0)")
        }
    }
}

struct AutocompleteChatRepairsAcceptanceTests {
    typealias Trees = ChatTrees
    typealias Repairs = ChatRepairTrees

    @Test(arguments: ["AXTextField", "AXTextArea"], [ChatTrees.messages, ChatTrees.whatsApp, ChatTrees.telegram, ChatTrees.line])
    func v1_aListOfChatsUnderASearchBoxGivesNothing(role: String, app: String) throws {
        for page in [false, true] {
            let read = try Trees.texts(Repairs.listUnderAField(role: role, page: page), app: app)
            #expect(read.isEmpty, "\(page ? "page" : "native window"): \(read)")
        }
    }

    @Test(arguments: 0...5)
    func v1_aChatScrolledUpStillGivesItsMessages(under: Int) throws {
        let read = try Trees.texts(Repairs.scrolledUp(rowsUnderTheField: under), app: Trees.line)
        #expect(read == (0..<6).map { "Pane words \($0)" })
    }

    @Test(arguments: ChatTrees.recorded)
    func v1_theRecordedChatsStillGiveTheirMessages(recorded: ChatTrees.Recorded) throws {
        #expect(try Trees.texts(try recorded.tree(), app: recorded.app).count >= 2)
    }

    @Test(arguments: [0, 1, 2])
    func v2_withTheCaretInAThreadsBoxOnlyThatThreadsMessagesCome(caret: Int) throws {
        let names = ["One", "Two", "Three"]
        let tree = Repairs.threads(names.enumerated().map { index, name in
            .init(name: name, said: Repairs.thread(name, index * 10), caret: index == caret)
        })
        #expect(try Trees.texts(tree) == Repairs.thread(names[caret], caret * 10).map(\.line))
    }

    @Test func v2_aThreadAboveWithoutAReplyBoxIsNotReadEither() throws {
        let tree = Repairs.threads([
            .init(name: "One", said: Repairs.thread("One", 0)), .init(name: "Archived", said: Repairs.thread("Archived", 10), hasBox: false),
            .init(name: "Mine", said: Repairs.thread("Mine", 20), caret: true),
        ])
        #expect(try Trees.texts(tree) == Repairs.thread("Mine", 20).map(\.line))
    }

    @Test(arguments: [true, false])
    func v2_aThreadOfPicturesOnlyGivesNothingOfTheThreadAbove(boxAbove: Bool) throws {
        let tree = Repairs.threads([
            .init(name: "Above", said: Repairs.thread("Above", 0), hasBox: boxAbove),
            .init(name: "Pictures", said: Repairs.thread("Pictures", 10), caret: true, picture: true),
        ])
        let read = try Trees.texts(tree)
        #expect(read.isEmpty, "\(read)")
    }

    @Test(arguments: [true, false])
    func v2_whenNoRowOfTheListHasAMessageIDNothingComes(boxAbove: Bool) throws {
        let tree = Repairs.threads([
            .init(name: "Above", said: Repairs.thread("Above", 0, ids: false), hasBox: boxAbove),
            .init(name: "Mine", said: Repairs.thread("Mine", 10, ids: false), caret: true),
        ])
        for app in [Trees.slack, Trees.line] {
            let read = try Trees.texts(tree, app: app)
            #expect(read.isEmpty, "\(app): \(read)")
        }
    }

    @Test(arguments: [ChatTrees.discord, "com.hnc.discordptb", "com.hnc.discordcanary", "com.hnc.Discord", ChatTrees.slack])
    func v3_filesThatWaitInTheMessageBoxAreNoMessages(app: String) throws {
        let said = Repairs.said(in: app)
        let tree = Repairs.chat(.init(app: app, messages: said, files: ["example-plan.pdf", "example-photo.png"]))
        #expect(try Trees.texts(tree, app: app) == said.map(\.line))
    }

    @Test(arguments: [ChatTrees.discord, ChatTrees.slack])
    func v3_filesInTheMessageBoxOfAnEmptyChatGiveNothing(app: String) throws {
        let tree = Repairs.chat(.init(app: app, messages: [], files: ["example-plan.pdf"], fileIDs: ["upload-1"]))
        let read = try Trees.texts(tree, app: app)
        #expect(read.isEmpty, "\(read)")
    }

    @Test(arguments: [ChatTrees.discord, ChatTrees.slack], [nil, "message-1", "chat-message-7", "messages-chat-messages-1"] as [String?])
    func v3_aRowWithoutTheAppsMessageIDIsNoMessage(app: String, id: String?) throws {
        let said = Repairs.said(in: app)
        let tree = Repairs.chat(.init(app: app, messages: [said[0], Trees.Said(id, "Example", "10:09 AM", "No message words"), said[1]]))
        let read = try Trees.texts(tree, app: app)
        #expect(read == [said[0].line, said[1].line])
        let alone = try Trees.texts(Repairs.chat(.init(app: app, messages: [Trees.Said(id, "Example", "10:09 AM", "No message words")])), app: app)
        #expect(alone.isEmpty, "\(alone)")
    }

    @Test(arguments: [ChatTrees.slack, ChatTrees.discord], [0, 1, 2])
    func v4_aMessageBeingEditedIsLeftOutWholeAndTheOthersCome(app: String, edited: Int) throws {
        let said = Repairs.said(in: app)
        let read = try Trees.texts(Repairs.chat(.init(app: app, messages: said, edited: edited)), app: app)
        #expect(read == said.indices.filter { $0 != edited }.map { said[$0].line })
    }

    @Test(arguments: [ChatTrees.slack, ChatTrees.discord])
    func v4_theOnlyMessageBeingEditedGivesNothing(app: String) throws {
        let read = try Trees.texts(Repairs.chat(.init(app: app, messages: Repairs.said(in: app, 1), edited: 0)), app: app)
        #expect(read.isEmpty, "\(read)")
    }
}

struct AutocompleteChatReplyUnchangedAcceptanceTests {
    typealias Trees = ChatTrees
    typealias Repairs = ChatRepairTrees

    static func reply(_ tree: FixtureTree, app: String) throws -> [String]? { try Trees.reply(tree, app: app).map(DayLines.without) }

    @Test func v5_replyStillTakesTheListThatStandsUnderTheField() throws {
        let lines = try Self.reply(Repairs.listUnderAField(role: "AXTextField", page: false), app: Trees.line)
        #expect(lines == (0..<4).map { "Elsewhere chat \($0)" })
    }

    @Test func v5_replyStillReadsTheThreadsAsBefore() throws {
        let tree = Repairs.threads([
            .init(name: "Archived", said: Repairs.thread("Archived", 0), hasBox: false),
            .init(name: "Mine", said: Repairs.thread("Mine", 10), caret: true),
        ])
        #expect(try Self.reply(tree, app: Trees.slack) == (Repairs.thread("Archived", 0) + Repairs.thread("Mine", 10)).map(\.line))
        let untold = Repairs.threads([.init(name: "Mine", said: Repairs.thread("Mine", 10, ids: false), caret: true)])
        #expect(try Self.reply(untold, app: Trees.slack) == ["Heading Mine"] + Repairs.thread("Mine", 10, ids: false).map(\.line))
    }

    @Test func v5_replyStillReadsTheFilesInDiscordsMessageBox() throws {
        let tree = Repairs.chat(.init(app: Trees.discord, messages: Repairs.said(in: Trees.discord), files: ["example-plan.pdf"]))
        #expect(try Self.reply(tree, app: Trees.discord) == ["example-plan.pdf"])
    }

    @Test(arguments: [ChatTrees.slack, ChatTrees.discord])
    func v5_replyStillReadsAMessageBeingEdited(app: String) throws {
        let said = Repairs.said(in: app)
        let lines = try #require(try Self.reply(Repairs.chat(.init(app: app, messages: said, edited: 1)), app: app))
        #expect(lines.count == 3 && lines.first == said[0].line && lines.last == said[2].line, "\(lines)")
        #expect(lines.contains { $0.contains("Unsaved example words") }, "\(lines)")
    }
}
