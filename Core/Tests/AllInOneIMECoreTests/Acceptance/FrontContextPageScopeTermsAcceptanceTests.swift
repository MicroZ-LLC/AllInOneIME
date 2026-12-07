import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: the terms. What is no text
// (B4: off screen, controls' labels, toolbars, tab groups, menu bars) never makes a thread; a wrapper of landmarks is a
// pane only with at most 40 characters of label and 150 of headings and labels (B5).

struct FrontContextPageScopeTermsAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Suite = FrontContextPageScopeTermsAcceptanceTests

    // MARK: - B4: what is no text

    /// A new chat beside a navigation landmark (the first level with a pane, C14), its pane ("pane") holding `content`
    /// before the box: under 200 characters of text before the box makes it the box's own pane (C14c), 200 a thread.
    static func paneBesideNavigation(_ content: (PageColumn) -> [PageNode]) -> PageNode {
        let left = PageColumn(x: 0), right = PageColumn(x: 500)
        return Rig.web([.group([
            .landmark("AXLandmarkNavigation", (1...6).map { left.text("\(Rig.navigation)\(two($0)) Earlier chat") }),
            .group(content(right) + [.group([right.field("AXTextArea", "Message", "Hello", focused: true)])], id: "pane"),
        ])])
    }

    static let long = about("Notextword", 250)

    /// A button as Chrome reports one: its words a static text inside it.
    static func button(_ column: PageColumn, _ words: String, role: String = "AXButton") -> PageNode {
        let frame = column.next()
        return PageNode(role: role, label: words, frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
    }

    static let noText: [PageScopeCase] = [
        PageScopeCase("a menu bar holding 250 characters of static text") { Suite.paneBesideNavigation { column in
            [PageNode(role: "AXMenuBar", children: [column.text(Suite.long)])]
        } },
        PageScopeCase("a toolbar holding 250 characters of static text") { Suite.paneBesideNavigation { column in
            [PageNode(role: "AXToolbar", children: [column.text(Suite.long)])]
        } },
        PageScopeCase("a tab group holding 250 characters of static text") { Suite.paneBesideNavigation { column in
            [PageNode(role: "AXTabGroup", children: (1...5).map { column.text(about("Notextword\(two($0)) tab", 50)) })]
        } },
        PageScopeCase("buttons whose labels hold 250 characters") { Suite.paneBesideNavigation { column in
            (1...5).map { column.button(about("Notextword\(two($0)) action", 50)) }
        } },
        PageScopeCase("buttons whose words are static text inside them, 250 characters") { Suite.paneBesideNavigation { column in
            (1...5).map { Suite.button(column, about("Notextword\(two($0)) action", 50)) }
        } },
        PageScopeCase("a checkbox, a radio button, a pop-up and a menu button, 250 characters of labels") {
            Suite.paneBesideNavigation { column in
                ["AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton"].map {
                    Suite.button(column, about("Notextword \($0)", 63), role: $0)
                }
            }
        },
        PageScopeCase("a one-line field holding 250 characters") { Suite.paneBesideNavigation { column in
            [column.field("AXTextField", "Subject", Suite.long)]
        } },
        PageScopeCase("250 characters scrolled above the window") { Suite.paneBesideNavigation { _ in
            [PageColumn.above(x: 500).text(Suite.long)]
        } },
        PageScopeCase("250 characters pinned to the window's edge 1 point high") { Suite.paneBesideNavigation { _ in
            [PageColumn.pinned(x: 500).text(Suite.long)]
        } },
        PageScopeCase("250 characters below the window") { Suite.paneBesideNavigation { _ in
            [PageColumn.below(x: 500).text(Suite.long)]
        } },
    ]

    @Test(arguments: noText)
    func b4_whatIsNoTextMakesNoThread(_ item: PageScopeCase) {
        Rig.expectScoped(item.page(), holds: ["[field: Message] Hello"], not: [Rig.navigation], chip: .pane, node: "pane",
                         item.name)
    }

    /// The control: the same 250 characters as visible static text are a thread.
    @Test func b4_c14c_twoHundredFiftyCharactersOfTextMakeTheThread() {
        let page = Self.paneBesideNavigation { [$0.text(Suite.long)] }
        Rig.expectScoped(page, holds: ["Notextword", "[field: Message] Hello"], not: [Rig.navigation], chip: .thread,
                         node: "pane", "250 characters of static text")
    }

    // MARK: - B5, B6: a pane is a pane by its role, in view or not

    /// A new chat's pane ("pane": its heading, the box) beside `pane` (its text in `column`, the pane's own frame
    /// `frame`, as Chrome reports a group's), no other landmark: the first level with a pane (C14), so the chat is the
    /// box's own pane (C14c).
    static func newChatBeside(_ column: PageColumn, frame: CGRect, _ pane: (PageColumn) -> PageNode) -> PageNode {
        let right = PageColumn(x: 500)
        var node = pane(column)
        node.frame = frame
        return Rig.web([.group([
            node,
            .group([right.heading("Chatword New chat"), .group([right.field("AXTextArea", "Message", "Hello", focused: true)])],
                   id: "pane"),
        ])])
    }

    static let pinnedFrame = CGRect(x: 0, y: 40, width: 200, height: 1)
    static let aboveFrame = CGRect(x: 0, y: -3000, width: 200, height: 400)

    static func navigation(_ column: PageColumn) -> PageNode {
        .landmark("AXLandmarkNavigation", (1...6).map { column.text("\(Rig.navigation)\(two($0))") })
    }

    static let panesOutOfView: [PageScopeCase] = [
        PageScopeCase("a navigation landmark pinned to the window's edge 1 point high (a collapsed sidebar)") {
            Suite.newChatBeside(.pinned(x: 0), frame: Suite.pinnedFrame) { Suite.navigation($0) }
        },
        PageScopeCase("a navigation landmark scrolled above the window") {
            Suite.newChatBeside(.above(x: 0), frame: Suite.aboveFrame) { Suite.navigation($0) }
        },
        PageScopeCase("a table scrolled above the window") {
            Suite.newChatBeside(.above(x: 0), frame: Suite.aboveFrame) { column in
                column.table((1...6).map { ["\(Rig.inbox)\(two($0)) Ann", "Re: venue"] })
            }
        },
    ]

    /// B5 and B6 tell a landmark pane and a table pane by role and subrole alone (B4's "off screen" says what is text);
    /// a pane out of view is still the boundary: the chat is the box's own pane, not the visible page as before.
    @Test(arguments: panesOutOfView)
    func b5_b6_c14c_aPaneOutOfViewIsStillTheBoundary(_ item: PageScopeCase) {
        Rig.expectScoped(item.page(), holds: ["Chatword", "[field: Message] Hello"], not: [Rig.navigation, Rig.inbox],
                         chip: .pane, node: "pane", item.name)
    }

    // MARK: - B5: a wrapper of landmarks: at most 40 characters of label, 150 of headings and labels

    struct WrapperCase: Sendable, CustomTestStringConvertible {
        var name: String
        var pane: Bool
        var heading: Int
        var label: Int
        var testDescription: String { name }
    }

    static let wrappers: [WrapperCase] = [
        WrapperCase(name: "a 40-character label", pane: true, heading: 0, label: 40),
        WrapperCase(name: "a 41-character label", pane: false, heading: 0, label: 41),
        WrapperCase(name: "a 150-character heading", pane: true, heading: 150, label: 0),
        WrapperCase(name: "a 151-character heading", pane: false, heading: 151, label: 0),
        WrapperCase(name: "a 110-character heading and a 40-character label", pane: true, heading: 110, label: 40),
        WrapperCase(name: "a 111-character heading and a 40-character label", pane: false, heading: 111, label: 40),
    ]

    /// A wrapper holding the case's heading and label, then a navigation and a complementary landmark, after the box's
    /// branch at a level with 650 characters of messages before it (FrontContextPageScopePanesAcceptanceTests). A pane:
    /// the level goes, the landmarks' text cut, the wrapper's own heading and label kept (C14b, D20). Not a pane: the
    /// landmarks are the content's (B5), the level is the thread (C16) and goes whole.
    static func wrapper(_ item: WrapperCase, _ column: PageColumn) -> PageNode {
        .group((item.heading > 0 ? [column.heading(exactly("Wrapheadword", item.heading))] : [])
               + (item.label > 0 ? [column.text(exactly("Wraplabelword", item.label))] : [])
               + [.landmark("AXLandmarkNavigation", [column.text("Wrapinnerword Files · Links")]),
                  .landmark("AXLandmarkComplementary", [column.text(about("Wrapinnerword members", 120))])])
    }

    @Test(arguments: wrappers)
    func b5_d20_aWrapperOfLandmarksIsAPaneWithinItsLimits(_ item: WrapperCase) {
        let page = FrontContextPageScopePanesAcceptanceTests.besideTheBox { Self.wrapper(item, $0) }
        let own = (item.heading > 0 ? ["Wrapheadword"] : []) + (item.label > 0 ? ["Wraplabelword"] : [])
        Rig.expectScoped(page, holds: (1...4).map(Rig.body) + [Rig.draft] + own + (item.pane ? [] : ["Wrapinnerword"]),
                         not: [Rig.banner] + (item.pane ? ["Wrapinnerword"] : []), chip: .thread, node: "level", item.name)
    }
}
