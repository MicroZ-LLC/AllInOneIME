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

    @Test func aChromiumBrowserIsLeftToTheSessionsOwnRule() throws {
        let report = try WebViewApps079SelectionChild.run("wakes:chrome")
        #expect(report["wakesTree"] != nil, "premise: the child told nothing about Chrome: \(report)")
    }
}

@Suite(.serialized)
struct ChatWebAreaReadAcceptanceTests {
    static let teamsKind = "browser=false chromium=true electron=false webViewHost=true"
    static let electronKind = "browser=false chromium=true electron=true webViewHost=false"

    static func read(_ kind: String, _ nodes: [LarkNode]) throws -> GateReport {
        try WebViewApps079SelectionChild.run("front:tree:\(kind):" + LarkConversation.encoded(nodes))
    }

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
}

struct LarkWalkShapesAcceptanceTests {
    @Test func aMainLandmarkInsideTheFocusedWebAreaIsNotAnotherPane() {
        let tree = LarkTree(LarkConversation.window(mainLandmark: true))
        let (lines, source) = LarkConversationWalkAcceptanceTests.read(tree)
        #expect(source != nil, "the walk gave no conversation for messages wrapped in one AXLandmarkMain")
        #expect(lines == LarkConversation.messages, "the messages in the main landmark are not read in order: \(lines)")
    }

    @Test func aNavigationPaneInsideTheFocusedWebAreaTakesNothing() {
        let tree = LarkTree(LarkConversation.window(navigation: true))
        let (lines, _) = LarkConversationWalkAcceptanceTests.read(tree)
        for chat in LarkConversation.otherChats { #expect(!lines.contains { $0.contains(chat) }, "another pane's chat was taken: \(chat)") }
        #expect(lines.isEmpty, "something was taken from a web area that holds a navigation pane: \(lines)")
    }
}
