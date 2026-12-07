import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// The second review of the page scope (0.7.7), P1: with the caret in a message box whose thread or pane shows nothing
/// (a new chat's box scrolled out of view), nothing is readable; the window's text never goes in its place, in a
/// browser or an Electron app as in a chat app (`FrontContextWays`).
struct FrontContextScopedPageTests {
    /// A browser's window: the other chats beside a new chat's pane, whose box is scrolled out of view; the other chats
    /// a navigation landmark (`sidebar` "AXGroup/AXLandmarkNavigation") or a list of links ("AXList").
    static func dump(sidebar: String) -> String {
        """
        AXWindow (0,0,1200,800) title=T12|nl=0
          AXWebArea (0,40,1200,760) title=T12|nl=0
            AXGroup (0,40,1200,760)
              \(sidebar) (0,40,300,760)
                AXGroup (0,40,300,40)
                  AXLink (0,40,300,40)
                    AXStaticText (10,50,280,20) val=T40|nl=0
                AXGroup (0,80,300,40)
                  AXLink (0,80,300,40)
                    AXStaticText (10,90,280,20) val=T40|nl=0
                AXGroup (0,120,300,40)
                  AXLink (0,120,300,40)
                    AXStaticText (10,130,280,20) val=T40|nl=0
              AXGroup (300,40,900,760)
                AXGroup (300,800,900,0)
                  AXTextArea (300,800,900,0) <== FOCUSED
        """
    }

    static let sidebars = ["AXGroup/AXLandmarkNavigation", "AXList"]

    /// The same page as the page reader reports it (`PageNode`s): what `PageContext.make` scopes.
    static func page(_ tree: FixtureTree) -> PageNode {
        func node(_ element: Int) -> PageNode {
            let role = tree.string(element, kAXRoleAttribute) ?? "AXGroup"
            return PageNode(role: role, subrole: tree.string(element, kAXSubroleAttribute), value: tree.string(element, kAXValueAttribute),
                            focused: element == tree.focused,
                            frame: tree.frame(of: element), children: tree.children(of: element).map(node))
        }
        return node(1)  // the web area
    }

    /// What the reader of the window in front gives `app` for the page read `read`, and how often the window was read.
    static func front(app: String, read: PageContext, tree: FixtureTree) -> (FrontContext?, Int) {
        var windowReads = 0
        let context = FrontContextWays.context(app: app, name: "Browser", read: .page(read)) {
            windowReads += 1
            var walk = FrontWindowWalk(tree: tree, elements: 6000)
            return walk.read(0, title: tree.string(0, kAXTitleAttribute))
        }
        return (context, windowReads)
    }

    /// The message box's pane showing nothing: nothing readable in Safari, Chrome and an Electron app, never the window
    /// (whose text holds the other chats' titles); beside a navigation landmark as beside a list of links.
    @Test(arguments: sidebars) func aScopedPageThatShowsNothingIsNothingNotTheWindow(sidebar: String) throws {
        let tree = FixtureTree(Self.dump(sidebar: sidebar))
        let viewport = try #require(tree.frame(of: 0))
        let read = PageContext.make(page: Self.page(tree), url: "https://chat.example.com/new", title: "New chat",
                                    selection: nil, viewport: viewport)
        #expect(read.scoped && read.thread == nil && read.visible == nil)
        #expect(FrontContext(app: "Browser", source: .page(read)).isEmpty)
        // The window's text would hold the other chats' titles.
        var walk = FrontWindowWalk(tree: tree, elements: 6000)
        let window = FrontContext(app: "Browser", source: walk.read(0, title: nil))
        let titles: Set = [7, 10, 13]  // the links' texts, by number
        #expect(titles.isSubset(of: FixtureTree.elements(in: window.text(limit: ReplyContext.Limits.message))))
        for app in ["com.apple.Safari", "com.google.Chrome", "com.microsoft.VSCode"] {
            let (context, windowReads) = Self.front(app: app, read: read, tree: tree)
            #expect(context == nil, "\(app): \(context.map { $0.text(limit: 4000) } ?? "")")
            #expect(windowReads == 0, "\(app)")
        }
    }

    /// A page read with no message box that holds nothing (a blank page) still falls back to the window, as before; a
    /// scoped read with a selection is the selection.
    @Test func anUnscopedEmptyPageStillFallsBackAndASelectionGoes() {
        let tree = FixtureTree(Self.dump(sidebar: "AXList"))
        let (blank, reads) = Self.front(app: "com.apple.Safari", read: PageContext(url: "https://example.com", title: "Blank"), tree: tree)
        #expect(blank != nil && reads == 1)
        let selected = PageContext(url: "u", title: "t", selection: "SELECTED-TEXT", scoped: true)
        let (context, windowReads) = Self.front(app: "com.apple.Safari", read: selected, tree: tree)
        #expect(context?.text(limit: 4000).contains("SELECTED-TEXT") == true && windowReads == 0)
    }
}
