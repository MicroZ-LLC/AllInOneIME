import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct AutocompleteChatRandomTreesAcceptanceTests {
    typealias Trees = ChatTrees

    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    struct Chat {
        var tree: FixtureTree
        var messages: [String]
        var app: String
    }

    static func words(_ mark: String, _ random: inout Seeded) -> String {
        "\(mark) " + String(repeating: "x", count: Int.random(in: 1...70, using: &random))
    }

    static func nest(_ depth: Int, _ node: String, in built: inout Trees.Built, _ random: inout Seeded) -> Int {
        let extra = Int.random(in: 0...2, using: &random)
        for level in 0..<extra { built.add(depth + level, "AXGroup \(node)") }
        return depth + extra
    }

    static func dayLine(_ number: Int, y: Int, to built: inout Trees.Built) {
        built.add(5, "AXGroup id=message-list_\(1_700_000_000_000 + number).D00EXAMPLE (200,\(y),600,20)")
        built.add(6, "AXStaticText (300,\(y),150,20)", value: "Day line \(number)")
        built.add(5, "AXGroup id=message-list_\(1_700_000_000_000 + number)divider (200,\(y),600,10)")
        built.add(6, "AXStaticText (300,\(y),150,20)", value: "Divider \(number)")
    }

    static func chat(_ seed: UInt64) -> Chat {
        var random = Seeded(state: seed)
        let app = [Trees.slack, Trees.discord, Trees.line].randomElement(using: &random) ?? Trees.slack
        var built = Trees.Built()
        var messages: [String] = []
        Trees.page(&built)
        if Bool.random(using: &random) { Trees.sidebar(&built) }
        built.add(2, "AXGroup (200,0,600,800)")
        built.add(3, "AXGroup/AXApplicationDialog (200,0,600,800)")
        built.add(4, "AXList (200,40,600,640)")
        for number in 0..<Int.random(in: 1...14, using: &random) {
            let y = 50 + number * 40
            if app == Trees.slack, Int.random(in: 0..<4, using: &random) == 0 { dayLine(number, y: y, to: &built) }
            let id = app == Trees.slack ? " id=\(Trees.slackID(number))" : app == Trees.discord ? " id=\(Trees.discordID(number))" : ""
            built.add(5, "AXGroup\(id) (200,\(y),600,40)")
            var parts: [String] = []
            for part in 0..<Int.random(in: 1...5, using: &random) {
                let depth = nest(6, "(200,\(y),600,40)", in: &built, &random)
                parts.append(words("m\(number)p\(part)", &random))
                built.add(depth, "AXStaticText (210,\(y),500,20)", value: parts[part])
            }
            messages.append(parts.joined(separator: " "))
        }
        if Bool.random(using: &random) {
            built.add(4, "AXGroup (200,680,600,20)")
            built.add(5, "AXStaticText (200,680,600,20)", value: "Somebody is typing")
        }
        let depth = nest(4, "(200,700,600,100)", in: &built, &random)
        Trees.field(&built, depth)
        if Bool.random(using: &random) { Trees.sidebar(&built) }
        return Chat(tree: built.tree, messages: messages, app: app)
    }

    static func fitting(_ messages: [String]) -> [String] {
        var left = Autocomplete.messagesRead
        return messages.reversed().prefix { message in
            left -= message.count
            return left >= 0
        }.reversed()
    }

    @Test func p25_whateverTheWindowLooksLikeOnlyThePanesNewestMessagesComeOldestFirst() throws {
        var wrong: [String] = [], cut = 0, whole = 0
        for seed in 0..<400 as Range<UInt64> {
            let chat = Self.chat(seed)
            let read = try Trees.texts(chat.tree, app: chat.app)
            if !Trees.isSuffix(read, of: chat.messages) || read.isEmpty && !Self.fitting(chat.messages).isEmpty {
                wrong.append("seed \(seed): \(read) of \(chat.messages)")
            }
            if read.count == chat.messages.count { whole += 1 } else { cut += 1 }
        }
        #expect(wrong.isEmpty, "\(wrong.count) windows, the first: \(wrong.first ?? "")")
        #expect(whole > 40 && cut > 40, "premise: \(whole) read whole, \(cut) cut by the characters")
    }

    @Test func p26_whereverTheTimeEndsInAnyWindowOnlyWholeNewestMessagesCome() throws {
        var wrong: [String] = []
        for seed in 1000..<1040 as Range<UInt64> {
            let chat = Self.chat(seed)
            let field = try #require(chat.tree.focused)
            let counted = SpentTree(tree: chat.tree)
            let full = Trees.read(counted, app: chat.app, focused: field).map(\.text)
            for stop in stride(from: 1, through: counted.calls.made, by: 3) {
                let read = Trees.read(SpentTree(tree: chat.tree, stopsAt: stop), app: chat.app, focused: field).map(\.text)
                if !Trees.isSuffix(read, of: full) { wrong.append("seed \(seed), call \(stop): \(read)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) reads, the first: \(wrong.first ?? "")")
    }
}
