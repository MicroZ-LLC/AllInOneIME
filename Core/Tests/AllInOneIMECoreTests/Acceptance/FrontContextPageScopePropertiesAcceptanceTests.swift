import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: the two properties that
// matter most, each over every page shape of these suites (FrontContextPageScopeShapes.swift) it applies to.
//  1. A conversation with 200 or more characters of messages before the box: what is sent holds its last message, in
//     "@ this" (at both request limits), `@agent` (in `<thread>`) and `@reply` (in `<thread>`), never the draft alone
//     (the third review's finding: a formatting bar or a "Replying to …" line before the box made the scope the draft).
//  2. A page with a sidebar, an inbox, a navigation, a banner, a details pane or a page behind a dialog: none of their
//     text is sent, in "@ this", `@agent` and `@reply` alike (A2, B5-B11, C13, C14).

struct FrontContextPageScopePropertiesAcceptanceTests {
    typealias Rig = PageScopeRig

    static let conversations = PageScopeShapes.all.filter { $0.last != nil }
    static let withPanes = PageScopeShapes.all.filter { !$0.never.isEmpty }

    @Test(arguments: conversations)
    func everyConversationSendsItsLastMessage(_ shape: PageShape) throws {
        let last = try #require(shape.last)
        let page = shape.page()
        for (command, sent) in Rig.commands(page) {
            #expect(sent.contains(last), "\(shape.name), \(command): the last message isn't sent: \(sent)")
            if !command.hasPrefix("@ this") {
                let thread = PageContextAcceptanceTests.tagBody("thread", in: sent) ?? ""
                #expect(thread.contains(last), "\(shape.name), \(command): the last message isn't in <thread>: \(sent)")
            }
        }
        let context = Rig.context(page)
        #expect(context.scoped && context.visible == nil, "\(shape.name): not scoped: \(context.visible ?? "")")
    }

    @Test(arguments: withPanes)
    func noSidebarInboxNavigationBannerDetailsOrPageBehindIsEverSent(_ shape: PageShape) {
        for (command, sent) in Rig.commands(shape.page()) {
            for word in shape.never {
                #expect(!sent.contains(word), "\(shape.name), \(command): \"\(word)\" is sent: \(sent)")
            }
        }
    }

    /// The catalogue covers what the two properties are about.
    @Test func theShapesCoverBothProperties() {
        #expect(Self.conversations.count >= 40, "\(Self.conversations.count) conversations")
        #expect(Self.withPanes.count >= 80, "\(Self.withPanes.count) pages with panes")
        let names = Set(PageScopeShapes.all.map(\.name))
        #expect(names.count == PageScopeShapes.all.count, "two shapes share a name")
        for kind in Rig.Bar.allCases {
            #expect(Self.conversations.contains { $0.name.contains(kind.rawValue) }, "no conversation with \(kind.rawValue)")
        }
        for kind in Rig.Line.allCases {
            #expect(Self.conversations.contains { $0.name.contains(kind.rawValue) }, "no conversation with \(kind.rawValue)")
        }
    }
}
