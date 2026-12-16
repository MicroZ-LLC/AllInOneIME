import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "the AI calls the user 'you'" (owner, 2026-12-15, found by on-screen checks of RC2): with "Your
// name" set, the line a request that takes the window carries (`Prompt.yourName`) said only who the user is, and the AI
// still wrote "Alex Chen shared…" instead of "You shared…". Spec: the line tells the AI to call the user "you" in its
// answer, never by these names; it still says who the user is (the names as entered, the whitespace around them
// trimmed), is still nil without a name, still in English whatever the interface language, still once per request that
// takes the window. Written from the spec by a separate agent (AGENTS.md rule 11); the requests driven as
// YourNameAcceptanceTests drives them (its stand-ins and helpers, not its `line`, which is the old sentence). How the
// spec's words are read (the sentence itself isn't pinned):
//  Y1. "Tells the AI to call the user 'you'": the line has the word you in double quotes (`"you"`).
//  Y2. "Never by these names, in its answer": the line has "never" and speaks of the AI's answer (one of "answer",
//      "reply", "response", "respond"), any case.
//  Y3. "Still says who the user is": the names as entered are in the line; whitespace around them trimmed (the line for
//      "  Alex Example, alexe \n" is the line for "Alex Example, alexe").
//  Y4. "In English": no Chinese in the line, and with the interface in Chinese the request carries that same line.
//  Y5. "Once per request that takes the window": the request the model got carries the line exactly once (counted over
//      its instructions, examples and prompt), for Ask AI · with what's in front, `@reply` and `@translate 这个`.

@Suite(.serialized, FrontContextOn())
struct YourNameCallsYouAcceptanceTests {
    typealias Named = YourNameAcceptanceTests
    typealias Rig = AskRowsRig
    typealias Request = AskRowsRig.Request

    static let names = "Alex Example, alexe"

    /// What the spec asks of the line (Y1-Y4): the parts it lacks, none when it has them all.
    static func missing(_ line: String, names: String = names) -> [String] {
        let lower = line.lowercased()
        var missing: [String] = []
        if !line.contains(names) { missing.append("the names") }
        if !line.contains("\"you\"") { missing.append("\"you\"") }
        if !lower.contains("never") { missing.append("never") }
        if !["answer", "reply", "response", "respond"].contains(where: lower.contains) { missing.append("the answer") }
        if line.unicodeScalars.contains(where: { (0x3000...0x9FFF).contains($0.value) || (0xFF00...0xFFEF).contains($0.value) }) {
            missing.append("English only")
        }
        return missing
    }

    // MARK: - The line

    /// The line for "Alex Example, alexe": who the user is, and to call them "you" in the answer, never by these names.
    @Test func theLineSaysWhoTheUserIsAndToCallThemYou() throws {
        let line = try #require(Prompt.yourName(Self.names), "no line for a name")
        #expect(Self.missing(line).isEmpty, "missing \(Self.missing(line)): \(line)")
    }

    /// One name, names without a space after the comma: each as entered, and the same instruction.
    @Test(arguments: ["alexe", "Alex Example,alexe"])
    func theLineHasTheNamesAsEntered(names: String) throws {
        let line = try #require(Prompt.yourName(names), "no line for \(names)")
        #expect(Self.missing(line, names: names).isEmpty, "missing \(Self.missing(line, names: names)): \(line)")
    }

    /// Whitespace around the names is trimmed; empty or only whitespace: no line (as before).
    @Test func theNamesAreTrimmedAndNoNameHasNoLine() throws {
        #expect(Prompt.yourName("  Alex Example, alexe \n") == Prompt.yourName(Self.names))
        for blank in ["", "   ", " \t\n "] {
            #expect(Prompt.yourName(blank) == nil, "a line for \"\(blank)\"")
        }
    }

    // MARK: - In the request (Y4, Y5)

    /// Ask AI · with what's in front (One @ with a pointer, `@question`) with a name set: the request carries the line
    /// once, and it says to call the user "you".
    @Test(arguments: Named.askRequests)
    func withWhatsInFront_theRequestCarriesTheLineOnce(request: Request) async throws {
        let line = try #require(Prompt.yourName(Self.names))
        let sent = try #require(try await Named.ask(request, row: Rig.second, config: Named.config(Self.names)), "nothing sent")
        #expect(sent.prompt.contains(Rig.windowLine), "the window's text didn't go: \(Named.shown(sent))")
        #expect(Named.occurrences(of: line, in: sent) == 1, "the line \(Named.occurrences(of: line, in: sent)) times: \(Named.shown(sent))")
        #expect(Self.missing(line).isEmpty, "missing \(Self.missing(line)): \(line)")
    }

    /// The interface in Chinese: the same English line, once.
    @Test func withWhatsInFront_theLineIsInEnglishWhateverTheInterfaceLanguage() async throws {
        let line = try #require(Prompt.yourName(Self.names))
        let field = Named.Field(Named.Shell(Named.Suite.window), config: Named.config(Self.names, uiLanguage: "zh"))
        Request("", "总结下这个", pinyin: "zongjiexiazhege").write(field)
        try #require(Rig.texts(field).first == "问 AI · 带上眼前的内容", "not first: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 }, "the window wasn't read")
        Rig.move(field, to: 0)
        field.press(FakeHost.enter)
        await field.settle { !field.model.requests.isEmpty }
        let sent = try #require(field.model.requests.first, "nothing sent: \(Rig.shown(field))")
        #expect(Named.occurrences(of: line, in: sent) == 1, "\(Named.shown(sent))")
        #expect(Self.missing(line).isEmpty, "missing \(Self.missing(line)): \(line)")
    }

    /// `@reply` in a chat app and `@translate 这个`: the line once; `@reply`'s says to write the replies as the user (owner
    /// 2026-12-15), `@translate`'s to call the user "you".
    @Test(arguments: Named.taking)
    func commandsThatTakeTheWindow_carryTheLineOnce(taking: Named.Taking) async throws {
        let line = try #require(Prompt.yourName(Self.names, asReply: taking.asReply))
        let sent = try #require(await Named.send(taking, config: Named.config(Self.names)), "nothing sent")
        #expect(sent.prompt.contains(Named.Suite.marker), "the window's text didn't go: \(Named.shown(sent))")
        #expect(Named.occurrences(of: line, in: sent) == 1, "the line \(Named.occurrences(of: line, in: sent)) times: \(Named.shown(sent))")
        if taking.asReply {
            #expect(line.contains(Self.names) && line.contains("write the replies as the user") && !line.contains("\"you\""), "\(line)")
        } else {
            #expect(Self.missing(line).isEmpty, "missing \(Self.missing(line)): \(line)")
        }
    }
}
