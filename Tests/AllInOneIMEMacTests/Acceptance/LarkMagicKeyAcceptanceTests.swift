import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct LarkMagicKeyAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("lark-key:" + way) }

    static let placeholder = "Message yourself to keep a memo\u{FEFF}"

    @Test(arguments: [("tilde-empty", "~"), ("at-empty", "@")])
    func inAnEmptyBoxThatTellsItsPlaceholderAndAFillerTheKeyOpensTheList(way: String, trigger: String) throws {
        let report = try Self.run(way)
        #expect(report["textBefore"] == Self.placeholder, "premise: \(report)")
        #expect(report["took"] == "true", "the key was left to the app: \(report)")
        #expect(report["panel"] == "true" && report["draft"] == trigger, "the list did not open: \(report)")
        let text = report["text"] ?? ""
        #expect(text.hasPrefix("Message yourself to keep a memo") && !text.contains(trigger), "the key went into the field: \(report)")
    }

    @Test(arguments: [("tilde-ab", "~"), ("at-ab", "@")])
    func afterTextTheKeyIsTypedAsItselfAndNoListOpens(way: String, trigger: String) throws {
        let report = try Self.run(way)
        #expect(report["textBefore"] == "ab", "premise: \(report)")
        #expect(report["panel"] == "false" && report["draft"] == "", "a list opened after text: \(report)")
        #expect(report["text"] == "ab" + trigger, "the key was not typed as itself: \(report)")
    }
}
