import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct EmptyFrontWindowMacTests {
    static let textEdit = "com.apple.TextEdit"
    static let empty = FrontContext.Source.window(title: "Untitled", lines: [])

    static let reads: [FrontContext.Source?] = [
        nil,
        .conversation(name: "general", messages: []),
        .page(PageContext(url: "https://example.com", title: "Blank")),
    ]

    @Test(arguments: reads)
    func aWindowReadWithNoTextIsAnEmptyContext(read: FrontContext.Source?) throws {
        let found = FrontContextWays.context(app: Self.textEdit, name: "TextEdit", read: read) { Self.empty }
        let context = try #require(found)
        #expect(context.isEmpty && context.source == Self.empty, "\(context)")
    }

    @Test(arguments: reads)
    func aWindowThatCannotBeReadIsNil(read: FrontContext.Source?) {
        let context = FrontContextWays.context(app: Self.textEdit, name: "TextEdit", read: read) { nil }
        #expect(context == nil)
    }

    @Test func anEmptyTextEditDocumentIsAnEmptyContext() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600)
          AXScrollArea (0,0,800,600)
            AXTextArea (0,0,800,600) <== FOCUSED
        """)
        let found = FrontContextWays.context(app: Self.textEdit, name: "TextEdit", read: nil) {
            var walk = FrontWindowWalk(tree: tree, elements: 6000)
            return walk.read(0, title: "Untitled")
        }
        let context = try #require(found)
        #expect(context.isEmpty)
    }

    @Test(arguments: ["com.tinyspeck.slackmacgap", "com.apple.MobileSMS"])
    func aChatAppGivesNilWithoutAskingTheWindow(app: String) {
        var windowReads = 0
        let context = FrontContextWays.context(app: app, name: "Chat", read: nil) {
            windowReads += 1
            return Self.empty
        }
        #expect(context == nil && windowReads == 0)
    }

    @Test func aScopedPageOrAWindowNotToBeReadGivesNilWithoutAskingTheWindow() {
        var windowReads = 0
        let window = { () -> FrontContext.Source? in
            windowReads += 1
            return Self.empty
        }
        let scoped = PageContext(url: "https://example.com", title: "Blank", scoped: true)
        #expect(FrontContextWays.context(app: "com.apple.Safari", name: "Safari", read: .page(scoped), window: window) == nil)
        #expect(FrontContextWays.context(app: Self.textEdit, name: "TextEdit", read: nil, mayReadWindow: { false },
                                         window: window) == nil)
        #expect(windowReads == 0)
    }
}
