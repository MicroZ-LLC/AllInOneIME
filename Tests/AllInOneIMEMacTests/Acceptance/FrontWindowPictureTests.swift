import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct FrontWindowPictureTests {
    static func window(withPicture frame: String) throws -> FixtureTree {
        try FrontWindowWalkEmptyTests.emptied(FrontWindowWalkEmptyTests.window("""
          AXTextArea (0,0,800,100)
          AXGroup (0,200,800,400)
            AXImage \(frame)
        """), role: kAXTextAreaRole)
    }

    @Test(arguments: ["(0,200,64,64)", "(0,200,800,400)", "(0,200,64,300)"])
    func aWindowThatShowsAPictureIsNotAWindowWithNothingInIt(frame: String) throws {
        #expect(!FrontWindowWalkEmptyTests.holdsNoText(try Self.window(withPicture: frame)))
    }

    @Test(arguments: ["(0,200,16,16)", "(0,200,63,63)", "(0,200,800,63)", "(0,200,63,400)"])
    func aSmallIconLeavesAnEmptyWindowEmpty(frame: String) throws {
        #expect(FrontWindowWalkEmptyTests.holdsNoText(try Self.window(withPicture: frame)))
    }

    @Test func anEmptyWindowWithASmallIconIsAnEmptyContext() throws {
        let tree = try Self.window(withPicture: "(0,200,16,16)")
        let found = FrontContextWays.context(app: "com.apple.TextEdit", name: "TextEdit", read: nil) {
            var walk = FrontWindowWalk(tree: tree, elements: 6000)
            return walk.read(0, title: "Untitled")
        }
        let context = try #require(found)
        #expect(context.isEmpty)
    }
}
