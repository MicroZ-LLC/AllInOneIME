import AllInOneIMEMac
import Testing

struct NearbyFieldsTests {
    private static var chat: FixtureTree { FixtureTree("""
    AXWindow
      AXWebArea
        AXGroup
          AXGroup
            AXStaticText
          AXTextArea id=chat
        AXGroup
          AXGroup <== FOCUSED
            AXStaticText
          AXGroup
            AXTextArea id=thread
    """) }

    private static func first(_ wanted: Set<String>, elements: Int = 3000) throws -> (found: String?, asked: [String]) {
        let tree = chat
        var fields = NearbyFields(in: tree, elements: elements), asked: [String] = []
        let found = fields.first(near: try #require(tree.focused)) { field in
            let id = tree.string(field, "AXDOMIdentifier") ?? ""
            asked.append(id)
            return wanted.contains(id)
        }
        return (found.flatMap { tree.string($0, "AXDOMIdentifier") }, asked)
    }

    @Test func theBoxNearestToWhereTheFocusIsComesFirst() throws {
        #expect(try Self.first(["thread", "chat"]).found == "thread")
        #expect(try Self.first(["chat"]).asked == ["thread", "chat"])
    }

    @Test func aBoxOfAnotherChatIsNeverTaken() throws {
        let (found, asked) = try Self.first([])
        #expect(found == nil && asked == ["thread", "chat"])
    }

    @Test func aLargeWindowIsNotReadToItsEnd() throws {
        #expect(try Self.first(["chat"], elements: 4).found == nil)
    }
}
