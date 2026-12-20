import AllInOneIMECore
@testable import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

@Suite
struct FrontContextReaderAcceptanceTests {
    static let password = "hunter2-EXAMPLE-not-a-real-password"
    static let viewport = CGRect(x: 0, y: 0, width: 800, height: 600)

    struct Element {
        var attributes: [String: Any]
        var children: [Element] = []
    }

    static func element(_ role: String, y: CGFloat, _ attributes: [String: Any] = [:], children: [Element] = []) -> Element {
        var all = attributes
        all["AXRole"] = role
        all[FrontWindowNodes.frame] = CGRect(x: 20, y: y, width: 400, height: 22)
        return Element(attributes: all, children: children)
    }

    static func tree(_ element: Element) -> PageNode {
        var node = FrontWindowNodes.node(element.attributes)
        guard FrontWindowNodes.goesInto(node) else { return node }
        node.children = element.children.map(tree)
        return node
    }

    static func answer(_ root: PageNode) -> (lines: [String], text: String, chip: String) {
        let lines = FrontContext.windowLines(root, viewport: viewport)
        let context = FrontContext(app: "Example", source: .window(title: "Sign in", lines: lines))
        return (lines, context.text(limit: ReplyContext.Limits.message),
                context.chip(InterfaceWords(language: "en")))
    }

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
        #expect(text.contains("Sign in to Example"), "\(text)")
        #expect(text.contains("alice"), "\(text)")
        #expect(text.contains("Remember the milk"), "\(text)")
    }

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
