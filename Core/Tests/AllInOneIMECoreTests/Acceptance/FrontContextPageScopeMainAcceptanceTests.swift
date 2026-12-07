import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: a reply composer in a
// drawer after the page's main landmark takes main's posts (C14a), and what keeps it from doing so (C14b, C14c).

struct FrontContextPageScopeMainAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Suite = FrontContextPageScopeMainAcceptanceTests

    /// The page's main landmark ("main"): a heading and posts of about 1500 characters, a complementary "Related" inside
    /// a group of its own among them, and (`table`) a table of its own at the end, in a wrapper.
    static func main(_ column: PageColumn, side: PageColumn, table: Bool = false) -> PageNode {
        .landmark("AXLandmarkMain", id: "main", [
            column.heading("Postword Venue planning"),
            .group((1...10).map { column.text(about("Post\(two($0)) Ann:", 150)) } + [
                .group([.landmark("AXLandmarkComplementary", label: "Related", [side.text(about("Relatedword other topics", 120))])]),
            ]),
        ] + (table ? [.group([column.table((1...4).map { ["Tableword\(two($0)) attendee", "confirmed"] })])] : []))
    }

    /// A banner, a navigation, `intro` (text straight in the page), `mains` (main by default) and a drawer ("drawer")
    /// holding `heading`, `drawer` and the composer (the box holding `typed`), after them or (`drawerFirst`) before them.
    static func drawerPage(drawerFirst: Bool = false, typed: String = PageScopeRig.draft, heading: String? = nil,
                           intro: String? = nil,
                           mains: (PageColumn, PageColumn) -> [PageNode] = { [Suite.main($0, side: $1)] },
                           drawer: (PageColumn) -> [PageNode] = { _ in [] }) -> PageNode {
        let top = PageColumn(x: 0, y: 50), left = PageColumn(x: 0), middle = PageColumn(x: 300), side = PageColumn(x: 1300),
            low = PageColumn(x: 900, y: 900)
        let content = (intro.map { [middle.text($0)] } ?? []) + mains(middle, side)
        let drawerNode = PageNode.group((heading.map { [low.heading($0)] } ?? []) + drawer(low)
                                        + [.group([low.field("AXTextArea", "Reply", typed, focused: true)])], id: "drawer")
        return Rig.web([
            .landmark("AXLandmarkBanner", [top.text("\(Rig.banner) Example Community")]),
            .landmark("AXLandmarkNavigation", ["Home", "Topics"].map { left.text("\(Rig.navigation) \($0)") }),
        ] + (drawerFirst ? [drawerNode] + content : content + [drawerNode]), id: "page")
    }

    static let posts = (1...10).map { "Post\(two($0))" }
    static let notMain = [Rig.banner, Rig.navigation, "Relatedword"]
    static let lastPost = about("Post10 Ann:", 150)

    static let drawers: [PageScopeCase] = [
        PageScopeCase("a drawer holding only the composer") { Suite.drawerPage() },
        PageScopeCase("300 characters typed in the box (B4: a control's text is not text)") {
            Suite.drawerPage(typed: about("Typedword", 300))
        },
        PageScopeCase("a drawer holding a short label (no heading)") {
            Suite.drawerPage(drawer: { [$0.text("Replying to the topic")] })
        },
    ]

    /// Main's posts, then the composer, its line last, "this thread"; never the banner, the navigation, or "Related"
    /// inside main.
    @Test(arguments: drawers)
    func c14a_aComposerInADrawerAfterMainTakesMainsPosts(_ item: PageScopeCase) {
        let page = item.page()
        Rig.expectScoped(page, holds: ["Postword"] + Self.posts + ["[field: Reply]"], not: Self.notMain, chip: .thread,
                         node: "drawer", limits: [4000], item.name)
        Rig.expectScoped(page, holds: [Self.lastPost, "[field: Reply]"], not: Self.notMain, chip: .thread, node: "drawer",
                         limits: [1500], "\(item.name), on the device")
        for limit in Rig.limits {
            let lines = Rig.scopePart(Rig.front(page).text(limit: limit)).components(separatedBy: "\n")
            #expect(lines.last?.hasSuffix(Rig.here) == true, "\(item.name), \(limit): the box's line isn't last: \(lines)")
        }
    }

    /// Main's text is read with every landmark and table in it cut, at any depth.
    @Test func c14a_mainsTablesAndLandmarksAtAnyDepthAreCut() {
        let page = Self.drawerPage(mains: { [Suite.main($0, side: $1, table: true)] })
        Rig.expectScoped(page, holds: ["Postword", Self.lastPost, "[field: Reply]"], not: Self.notMain + ["Tableword"],
                         chip: .thread, node: "drawer", limits: [4000], "main holding a table of its own")
    }

    /// C14a doesn't apply, the drawer is no thread: the web area is the first level with a pane, with nothing of its own
    /// before the branch, so the branch (the drawer) is the scope, with too little before the box: its own pane, main
    /// never in it (C14c).
    static let noMainThread: [PageScopeCase] = [
        PageScopeCase("main after the drawer in reading order") { Suite.drawerPage(drawerFirst: true) },
        PageScopeCase("a drawer with a heading of its own") { Suite.drawerPage(heading: "Drawerword Reply to the topic") },
        PageScopeCase("two main landmarks") {
            Suite.drawerPage(mains: { column, side in
                [Suite.main(column, side: side),
                 .landmark("AXLandmarkMain", [side.text(about("Secondword another main", 300))])]
            })
        },
        PageScopeCase("main's text all in its own complementary landmark") {
            Suite.drawerPage(mains: { column, _ in
                [.landmark("AXLandmarkMain", [column.heading("Postword Venue planning"),
                                              .landmark("AXLandmarkComplementary",
                                                        (1...10).map { column.text(about("Post\(two($0)) Ann:", 150)) })])]
            })
        },
        PageScopeCase("main holding only a table") {
            Suite.drawerPage(mains: { column, _ in
                [.landmark("AXLandmarkMain", [column.table((1...10).map { ["Post\(two($0)) Ann", about("Weekly update", 60)] })])]
            })
        },
    ]

    @Test(arguments: noMainThread)
    func c14a_c14c_noMainBeforeAHeadlessComposerLeavesTheDrawerItsOwnPane(_ item: PageScopeCase) {
        Rig.expectScoped(item.page(), holds: ["[field: Reply]", Rig.draft], not: Self.notMain + ["Post01", "Post10", "Secondword"],
                         chip: .pane, node: "drawer", item.name)
    }

    /// With the drawer first, its line is the first after the title and the URL.
    @Test func c14c_aDrawerBeforeMainSendsItsLineAlone() {
        let sent = Rig.front(Self.drawerPage(drawerFirst: true)).text(limit: 4000)
        #expect(Rig.scopePart(sent) == "★ [field: Reply] \(Rig.draft)   \(Rig.here)", "\(sent)")
    }

    /// A drawer holding 200 or more characters of its own messages: the drawer, a thread, without main's posts (C14a:
    /// the branch holds 200 or more; C14c).
    @Test func c14c_aDrawerWithMessagesOfItsOwnIsTheThread() {
        let page = Self.drawerPage(drawer: { [.group(Rig.messages(4, $0))] })
        Rig.expectScoped(page, holds: (1...4).map(Rig.body) + [Rig.draft], not: Self.notMain + ["Postword", "Post01", "Post10"],
                         chip: .thread, node: "drawer", "a drawer with messages of its own")
    }

    /// The level's own text before the branch is 200 or more (text straight in the page beside its landmarks): C14a
    /// doesn't apply, C14b does: the web area, its panes (main among them) cut.
    @Test func c14a_c14b_theLevelsOwnTextBeforeTheBranchTakesTheLevelWithoutMain() {
        let page = Self.drawerPage(intro: about("Introword Welcome to the venue planning community", 250))
        Rig.expectScoped(page, holds: ["Introword", "[field: Reply]"], not: Self.notMain + ["Postword", "Post01", "Post10"],
                         chip: .thread, node: "page", "250 characters straight in the page before main and the drawer")
    }
}
