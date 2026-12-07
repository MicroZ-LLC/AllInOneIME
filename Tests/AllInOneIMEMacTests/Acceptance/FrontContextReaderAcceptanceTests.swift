import AllInOneIMECore
@testable import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

// Acceptance test for "front context for @" (0.7.7), point 11, written from the spec by a separate agent (AGENTS.md
// rule 11): a password field's value never appears in what the Mac's reader of the window in front returns. The reader
// itself walks Accessibility in the input method's target, which tests can't load; what it keeps of each element and
// whether it goes into one (`FrontWindowNodes.node`, `.goesInto`, this package's library) and how the tree becomes the
// window's text (`FrontContext.windowLines`, the core's) are its tree conversion, played here as the reader plays it:
// each element's attributes, as Accessibility names them, turned into a node, its children walked only where the walk
// goes into it, then the lines, then the front context the shell answers with. No Accessibility, no window.

@Suite
struct FrontContextReaderAcceptanceTests {
    static let password = "hunter2-EXAMPLE-not-a-real-password"
    static let viewport = CGRect(x: 0, y: 0, width: 800, height: 600)

    /// An element as Accessibility tells it: its attributes by name (and the frame the walk adds), what is in it.
    struct Element {
        var attributes: [String: Any]
        var children: [Element] = []
    }

    /// An element of `role` at row `y` of the window, with `attributes` besides.
    static func element(_ role: String, y: CGFloat, _ attributes: [String: Any] = [:], children: [Element] = []) -> Element {
        var all = attributes
        all["AXRole"] = role
        all[FrontWindowNodes.frame] = CGRect(x: 20, y: y, width: 400, height: 22)
        return Element(attributes: all, children: children)
    }

    /// The tree the reader builds: each element's node, and what is in it only where the walk goes into it.
    static func tree(_ element: Element) -> PageNode {
        var node = FrontWindowNodes.node(element.attributes)
        guard FrontWindowNodes.goesInto(node) else { return node }
        node.children = element.children.map(tree)
        return node
    }

    /// What the shell answers with for `root`: the window's lines in a front context, and its text and chip.
    static func answer(_ root: PageNode) -> (lines: [String], text: String, chip: String) {
        let lines = FrontContext.windowLines(root, viewport: viewport)
        let context = FrontContext(app: "Example", source: .window(title: "Sign in", lines: lines))
        return (lines, context.text(limit: ReplyContext.Limits.message),
                context.chip(InterfaceWords(language: "en")))
    }

    /// A sign-in window: a heading, a user name, password fields told every way Accessibility tells one (its subrole, a
    /// role of its own, its visible text read too, a text inside one), and a notes area.
    static func signInWindow() -> Element {
        let secureSubrole: [String: Any] = ["AXSubrole": "AXSecureTextField", "AXValue": password,
                                            FrontWindowNodes.visibleText: password]
        return Element(attributes: ["AXRole": "AXWindow", "AXTitle": "Sign in", FrontWindowNodes.frame: viewport], children: [
            element("AXStaticText", y: 10, ["AXValue": "Sign in to Example"]),
            element("AXTextField", y: 50, ["AXValue": "alice", FrontWindowNodes.visibleText: "alice"]),
            element("AXTextField", y: 90, secureSubrole),
            element("AXSecureTextField", y: 130, ["AXValue": password, FrontWindowNodes.visibleText: password]),
            element("AXGroup", y: 170, children: [
                element("AXTextField", y: 170, ["AXSubrole": "AXSecureTextField", "AXValue": password], children: [
                    element("AXStaticText", y: 170, ["AXValue": password]),
                ]),
                element("AXSecureTextField", y: 200, ["AXTitle": password], children: [
                    element("AXStaticText", y: 200, ["AXValue": password, "AXTitle": password, "AXDescription": password]),
                ]),
            ]),
            element("AXTextArea", y: 260, ["AXValue": "Remember the milk", FrontWindowNodes.visibleText: "Remember the milk"]),
        ])
    }

    @Test func point11_passwordFieldValueNeverInWhatTheReaderReturns() {
        let root = Self.tree(Self.signInWindow())
        let (lines, text, chip) = Self.answer(root)
        for line in lines { #expect(!line.contains(Self.password), "a line: \(line)") }
        #expect(!text.contains(Self.password), "the text sent: \(text)")
        #expect(!chip.contains(Self.password), "the chip: \(chip)")
        // The rest of the window is read (the conversion isn't simply empty).
        #expect(text.contains("Sign in to Example"), "\(text)")
        #expect(text.contains("alice"), "\(text)")
        #expect(text.contains("Remember the milk"), "\(text)")
    }

    /// Each way a password field is told: its node keeps no value, and the walk doesn't go into it.
    @Test func point11_passwordFieldNodeKeepsNoValue() {
        let told: [[String: Any]] = [
            ["AXRole": "AXTextField", "AXSubrole": "AXSecureTextField", "AXValue": Self.password],
            ["AXRole": "AXTextField", "AXSubrole": "AXSecureTextField", FrontWindowNodes.visibleText: Self.password],
            ["AXRole": "AXSecureTextField", "AXValue": Self.password, FrontWindowNodes.visibleText: Self.password],
            ["AXRole": "AXSecureTextField", "AXTitle": Self.password, "AXDescription": Self.password],
        ]
        for attributes in told {
            let node = FrontWindowNodes.node(attributes)
            #expect(node.value == nil, "\(attributes["AXRole"] ?? "") kept \(node.value ?? "")")
            #expect(node.label == nil || node.label?.contains(Self.password) == false, "label: \(node.label ?? "")")
            #expect(!FrontWindowNodes.goesInto(node), "the walk goes into a password field")
        }
    }

    /// Whatever the shell put in a password field's node (a value, a text inside it), the window's lines leave it out.
    @Test func point11_passwordValueTheShellPutThereIsLeftOut() {
        let root = PageNode(role: "AXWindow", frame: Self.viewport, children: [
            PageNode(role: "AXStaticText", value: "Account", frame: CGRect(x: 20, y: 10, width: 200, height: 20)),
            PageNode(role: "AXTextField", subrole: "AXSecureTextField", value: Self.password,
                     frame: CGRect(x: 20, y: 40, width: 200, height: 20),
                     children: [PageNode(role: "AXStaticText", value: Self.password, frame: CGRect(x: 20, y: 40, width: 200, height: 20))]),
            PageNode(role: "AXSecureTextField", value: Self.password, frame: CGRect(x: 20, y: 70, width: 200, height: 20)),
        ])
        let (lines, text, _) = Self.answer(root)
        #expect(!text.contains(Self.password), "\(lines)")
        #expect(text.contains("Account"), "\(lines)")
    }
}
