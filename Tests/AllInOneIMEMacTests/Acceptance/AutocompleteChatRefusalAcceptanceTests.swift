import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct AutocompleteChatRefusalAcceptanceTests {
    typealias Trees = ChatTrees

    static func read(_ tree: SpentTree, focused: [Int?], refused: [Bool] = []) -> (messages: [String], looks: Int, asks: Int) {
        var looks = 0, asks = 0
        let read = RecentMessages.read(tree, app: Trees.slack, focused: {
            defer { looks += 1 }
            return looks < focused.count ? focused[looks] : focused.last ?? nil
        }, refused: {
            defer { asks += 1 }
            return asks < refused.count ? refused[asks] : refused.last ?? false
        })
        return (read.map(\.text), looks, asks)
    }

    static func channel() throws -> (tree: SpentTree, field: Int) {
        let tree = Trees.channel(Trees.threeSaid)
        return (SpentTree(tree: tree), try #require(tree.focused))
    }

    @Test func p27_withNothingAgainstItTheMessagesCome() throws {
        let (tree, field) = try Self.channel()
        #expect(Self.read(tree, focused: [field]).messages == Trees.threeSaid.map(\.line))
    }

    @Test func p27_refusedAtTheStartNothingIsAskedOfTheApp() throws {
        let (tree, field) = try Self.channel()
        let read = Self.read(tree, focused: [field], refused: [true, false])
        #expect(read.messages.isEmpty)
        #expect(tree.calls.made == 0, "asked: \(tree.calls.log)")
        #expect(read.looks == 0, "the focus was looked at")
    }

    @Test func p27_refusedAtTheEndNothingComes() throws {
        let (tree, field) = try Self.channel()
        let read = Self.read(tree, focused: [field], refused: [false, true])
        #expect(read.messages.isEmpty, "\(read.messages)")
        #expect(read.asks == 2, "asked \(read.asks) times")
    }

    @Test func p27_withNothingInFocusNothingIsRead() throws {
        let (tree, _) = try Self.channel()
        #expect(Self.read(tree, focused: [nil]).messages.isEmpty)
        #expect(tree.calls.made == 0, "asked: \(tree.calls.log)")
    }

    @Test func p27_theFocusGoneAtTheEndNothingComes() throws {
        let (tree, field) = try Self.channel()
        #expect(Self.read(tree, focused: [field, nil]).messages.isEmpty)
    }

    @Test func p27_theFocusInAnotherFieldAtTheEndNothingComes() throws {
        let (tree, field) = try Self.channel()
        #expect(Self.read(tree, focused: [field, field - 1]).messages.isEmpty)
    }

    @Test(arguments: [kAXRoleAttribute, kAXSubroleAttribute])
    func p27_aPasswordFieldGivesNothing(attribute: String) throws {
        var tree = Trees.channel(Trees.threeSaid)
        let field = try #require(tree.focused)
        tree.set(attribute, of: field, to: "AXSecureTextField")
        #expect(try Trees.texts(tree).isEmpty)
    }

    @Test(arguments: [kAXRoleAttribute, kAXSubroleAttribute], [true, false])
    func p27_aFieldNotToldInTimeGivesNothing(attribute: String, late: Bool) throws {
        var tree = Trees.channel(Trees.threeSaid)
        let field = try #require(tree.focused)
        if late { tree.runOutOfTime(at: attribute, of: field) } else { tree.leaveUnanswered(attribute, of: field) }
        #expect(try Trees.texts(tree).isEmpty)
    }

    @Test func p27_aPasswordFieldAmongTheMessagesIsNeverRead() throws {
        var built = Trees.Built()
        Trees.page(&built)
        built.add(2, "AXGroup/AXApplicationDialog (200,0,600,800)")
        built.add(3, "AXList (200,40,600,600)")
        built.add(4, "AXGroup (200,60,600,40)")
        built.add(5, "AXStaticText (200,60,600,20)", value: "Example words")
        built.add(4, "AXGroup (200,100,600,40)")
        built.add(5, "AXTextField/AXSecureTextField (200,100,600,20)", value: "Example secret")
        built.add(6, "AXStaticText (200,100,600,20)", value: "Example secret inside")
        Trees.field(&built, 3)
        let read = try Trees.texts(built.tree, app: Trees.line)
        #expect(!read.contains { $0.contains("secret") }, "\(read)")
    }
}
