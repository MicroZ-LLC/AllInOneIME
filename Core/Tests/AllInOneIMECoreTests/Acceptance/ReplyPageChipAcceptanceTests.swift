import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the `@reply` fix (0.7.8 RC, point 2 of 4), written from the spec by a separate agent (AGENTS.md
// rule 11), with ReplyFixRig (ReplyReadElectronAcceptanceTests.swift). The product rule: the text of the window or web
// page in front is never sent to the AI before a chip in the panel names it. `@reply` in Chrome, the window's read giving
// nothing (nothing readable, refused, or never asked for), and the browser's page there to read
// (`SessionServices.page`): no chip named the page, so the page doesn't go. The implementer's choice (the smaller one):
// `@reply` goes without the page then; what was typed still goes.

@Suite(.serialized, FrontContextOn())
struct ReplyPageChipAcceptanceTests {
    typealias Rig = ReplyFixRig

    /// A word only the page has: a request is found to carry it by this.
    static let pageMarker = "quillvexpageword"
    static let pageContext = PageContext(url: "https://example.com/thread/7", title: "Marker Page",
                                         visible: "Marker Page\nCan you review the draft by Monday? \(pageMarker)")

    /// How the window's read gives nothing.
    enum NoWindow: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// The reader runs and finds nothing readable (nil).
        case readsNothing = "the reader answers nothing"
        /// The reader refuses: a private field.
        case refusesPrivate = "the reader refuses (private field)"
        /// Never asked for: no permission to read windows.
        case notAllowed = "never asked (no permission)"
        /// Never asked for: the password check never answered.
        case passwordUntold = "never asked (password check unanswered)"
        var testDescription: String { rawValue }
    }

    /// A Chrome field, secure input off, the page there to read; the window's read as `way` says.
    private func chromeField(_ way: NoWindow, english: Bool) -> (Rig.Field, Locked<Int>) {
        let pageReads = Locked(initialState: 0)
        let shell = Rig.Shell(nil)
        let field = Rig.Field(shell, app: Rig.chrome, english: english) { host in
            host.cannotTellPasswordField = true
            switch way {
            case .readsNothing:
                break
            case .refusesPrivate:
                host.session.services.frontContext = { app in
                    let read = shell.reader(for: app)
                    return { @Sendable in
                        _ = read?()
                        throw FrontContextRefusal.privateField
                    }
                }
            case .notAllowed:
                host.session.services.frontContextAllowed = { false }
            case .passwordUntold:
                host.fieldReadsWait = true
            }
            host.session.services.page = { _ in
                PageSource(wake: {}, release: {}, reader: {
                    { @Sendable in
                        pageReads.withLock { $0 += 1 }
                        return Self.pageContext
                    }
                })
            }
        }
        return (field, pageReads)
    }

    private static func sentThePage(_ field: Rig.Field) -> Bool {
        Rig.prompts(field).contains { $0.contains(pageMarker) }
    }

    /// Whether the composer's attachment names the page (a chip for it).
    private static func chipNamesPage(_ field: Rig.Field) -> Bool {
        guard case let .front(.ready(context))? = field.host.composer.attachment else { return false }
        if case .page = context.source { return true }
        return false
    }

    /// "@reply <text>", ⏎ (again while the draft stays): the typed words go, the page doesn't.
    @Test(arguments: NoWindow.allCases, Rig.Typed.both)
    func typedReplyGoesWithoutThePage(way: NoWindow, typed: Rig.Typed) async {
        let (field, _) = chromeField(way, english: typed.english)
        Rig.write(typed, in: field)
        #expect(field.host.composer.draft == "@reply " + typed.text, "\(field.host.composer.draft)")
        await field.wait(Rig.quiet)
        let chipBefore = Self.chipNamesPage(field)
        let sent = await Rig.returnAndAgain(field)
        await field.wait(Rig.quiet)
        #expect(sent, "nothing was sent: draft \(field.host.composer.draft)")
        #expect(Rig.prompts(field).first?.contains(typed.text) == true, "the typed words didn't go: \(Rig.prompts(field))")
        #expect(!Self.sentThePage(field), "the page went with no chip naming it (chip before ⏎: \(chipBefore)): \(Rig.prompts(field))")
        #expect(!Rig.sentTheWindow(field), "\(Rig.prompts(field))")
    }

    /// "@reply" with nothing typed, ⏎ (again while the draft stays): whatever goes, the page doesn't.
    @Test(arguments: NoWindow.allCases)
    func bareReplyDoesNotSendThePage(way: NoWindow) async {
        let (field, _) = chromeField(way, english: true)
        field.pick("reply")
        #expect(field.host.composer.draft == "@reply ", "\(field.host.composer.draft)")
        field.press(FakeHost.enter)
        await field.wait(Rig.quiet)
        if field.model.requests.isEmpty, !field.host.composer.draft.isEmpty { field.press(FakeHost.enter) }
        await field.wait(Rig.quiet * 2)
        #expect(!Self.sentThePage(field), "the page went with no chip naming it: \(Rig.prompts(field))")
    }
}
