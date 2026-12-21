import AllInOneIMECore
import AllInOneIMEMac
import Testing

typealias GateReport = WebViewApps079SelectionChild.Report

@Suite(.serialized)
struct ChatWebAreaGateAcceptanceTests {
    static func wakes(_ kind: String) throws -> Bool {
        let report = try WebViewApps079SelectionChild.run("wakes:" + kind)
        return report["wakesTree"] == "true"
    }

    @Test func theSessionsServicesSayALarkShapedAppsReadTellsTheField() throws {
        #expect(try Self.wakes("lark"), "services.wakesTree(Lark's id) is false: the session never calls the reader, as in the owner's log")
    }

    @Test func aWebViewHostStillTellsTheField() throws {
        #expect(try Self.wakes("teams"), "services.wakesTree(Teams) is false")
    }

    @Test func anElectronAppStillTellsTheField() throws {
        #expect(try Self.wakes("electron"), "services.wakesTree(an Electron chat app) is false")
    }

    @Test func aNativeAppDoesNotTellTheField() throws {
        #expect(try !Self.wakes("native"), "services.wakesTree(a native app) is true")
    }

    @Test func aChromiumBrowserIsLeftToTheSessionsOwnRuleAndItsTreeIsNotWokenByTheChatGate() throws {
        let report = try WebViewApps079SelectionChild.run("wakes:chrome")
        #expect(report["wakesTree"] != nil, "premise: the child told nothing about Chrome: \(report)")
        #expect(report["wakesTree"] == "false", "services.wakesTree(Chrome) is \(report["wakesTree"] ?? "?"): a browser is not a chat app's page")
    }
}

@Suite(.serialized)
struct ChatWebAreaReadAcceptanceTests {
    static let teamsKind = "browser=false chromium=true electron=false webViewHost=true"
    static let electronKind = "browser=false chromium=true electron=true webViewHost=false"

    static func read(_ kind: String, _ nodes: [LarkNode]) throws -> GateReport { try LarkRun.run(kind: kind, nodes) }

    nonisolated(unsafe) static let teams: Result<GateReport, Error> = Result { try read("teams", LarkConversation.webViewHost()) }
    nonisolated(unsafe) static let electron: Result<GateReport, Error> = Result { try read("electron", LarkConversation.electronChat()) }

    @Test func aBuiltWebAreaWithPanesBeforeTheFieldStillGivesTheMessagesAboveTheField() throws {
        let report = try Self.teams.get()
        #expect(report["kind"] == Self.teamsKind, "premise: Teams' bundle isn't told as a web view host: \(report["kind"] ?? "?")")
        #expect(report["front"] == "read", "the read gave \(report["front"] ?? "?"), not the conversation: \(report)")
        let text = report["frontText"] ?? ""
        for message in LarkConversation.messages { #expect(text.contains(message), "the context lacks the message \(message): \(text)") }
    }

    @Test func theNavigationPanesNamesAreNeverTheTeamsConversation() throws {
        let report = try Self.teams.get()
        let text = report["frontText"] ?? ""
        #expect(report["front"] == "read", "premise: the read gave \(report["front"] ?? "?"): \(report)")
        for chat in LarkConversation.otherChats { #expect(!text.contains(chat), "the navigation's name was taken: \(chat)") }
    }

    @Test func anElectronChatAppsWebAreaWithoutPanesGivesNoConversation() throws {
        let report = try Self.electron.get()
        #expect(report["kind"] == Self.electronKind, "premise: the app isn't told as an Electron app: \(report["kind"] ?? "?")")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        #expect(report["front"] != "read", "an Electron chat app's web area gave a conversation: \(report["frontText"] ?? "")")
        let text = report["frontText"] ?? ""
        for outside in LarkConversation.otherChats + LarkConversation.messages {
            #expect(!text.contains(outside), "the web area's text was taken: \(outside)")
        }
    }

    static func slowField(at seconds: Double) throws -> GateReport {
        let nodes = LarkConversation.webViewHost()
        let field = LarkRun.name(nodes.count - 1)
        return try LarkRun.run(kind: "teams", nodes, script: ["focus\t0.3\t\(LarkRun.name(2))", "focus\t\(seconds)\t\(field)"])
    }

    @Test func aWebViewHostsFieldThatTakesTheFocusAfterAFocusedNavigationPaneIsStillReadWithinTheWokenBudget() throws {
        let control = try Self.slowField(at: 1.0)
        LarkRun.expectRead(control, LarkConversation.messages, without: LarkConversation.otherChats, "control: the field takes the focus at 1 s")
        let report = try Self.slowField(at: 4.5)
        LarkRun.expectRead(report, LarkConversation.messages, without: LarkConversation.otherChats, "the field takes the focus at 4.5 s")
        #expect(LarkRun.seconds(report) > 4.4, "premise: the read ended after \(LarkRun.seconds(report)) s, before the field had the focus")
    }

    @Test func anElectronChatAppsFocusedWebAreaWithAProperConversationStillGivesNothing() throws {
        var body = LarkConversation.page(at: 3)
        for index in body.indices { body[index].focused = false }
        let nodes = [LarkNode(depth: 0, role: "AXWindow"), LarkConversation.group(at: 1), LarkNode(depth: 2, role: "AXWebArea", focused: true)] + body
        let report = try Self.read("electron", nodes)
        #expect(report["kind"] == Self.electronKind, "premise: not told as an Electron app: \(report["kind"] ?? "?")")
        #expect(report["front"] != "read", "an Electron chat app's web area gave a conversation: \(report["frontText"] ?? "")")
        LarkRun.expectNone(report, of: LarkConversation.transcript, "an Electron web area")
    }
}
