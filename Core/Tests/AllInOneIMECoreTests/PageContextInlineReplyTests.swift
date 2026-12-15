import Testing
@testable import AllInOneIMECore

// PR #317: repeated cards on a page, and an inline reply with different earlier messages in view.
struct PageContextInlineReplyTests {
    typealias Rig = PageScopeRig
    typealias Gmail = GmailThreadRig
    typealias Siblings = ThreadSiblingsRig

    @Test func matchingCardsBeforeAHeadinglessConversationStayPrivate() throws {
        let column = PageColumn(x: 400)
        let cards = [Siblings.profileCard, Siblings.aboutCard].map { Siblings.card($0, column, heading: false) }
        let page = Rig.web([Siblings.div(cards + [Siblings.conversationBranch(column, form: .region)])])
        let thread = try #require(Rig.context(page).thread)
        #expect(thread.contains(Siblings.first) && thread.contains(Siblings.last))
        let sent = [thread] + Rig.commands(page).map { $0.text }
        let leaked = Siblings.extras.filter { marker in sent.contains { $0.contains(marker) } }
        #expect(leaked.isEmpty)
    }

    // Keep the letter short enough that even the collapsed snippets fit in the thread.
    private func thread(_ column: PageColumn, older: [PageNode] = [], bodyRole: String? = nil) throws -> String {
        var letter = Gmail.fourth
        letter.lines = ["to me", letter.lines[1], "Booking details", letter.end]
        var incoming = Gmail.expandedNode(letter, column, body: .plain)
        if let bodyRole {
            // Mark up the second paragraph inside the body, leaving the header and recipients alone.
            incoming.children[2].children[1].role = bodyRole
        }
        let latest = Gmail.expandedNode(Gmail.fifth, column, body: .plain, after: Gmail.replyForm)
        let page = Gmail.chrome([Gmail.wrap(older + [incoming, latest])])
        let text = try #require(Rig.context(page).thread)
        let missing = [letter.start, letter.end, Gmail.fifth.start, Gmail.fifth.end, Rig.here].filter { !text.contains($0) }
        #expect(missing.isEmpty)
        return text
    }

    @Test(arguments: ["AXLink", "AXHeading"])
    func markupInTheIncomingMessage(_ role: String) throws {
        let column = PageColumn(x: 400)
        let older = [Gmail.first, Gmail.second].map { Gmail.collapsedNode($0, column) }
        let text = try thread(column, older: older, bodyRole: role)
        #expect(text.contains("Booking details"))
    }

    @Test func twoMessages() throws {
        _ = try thread(PageColumn(x: 400))
    }

    @Test func oneCollapsedRowStillInView() throws {
        let top = PageColumn.pinned(x: 400), column = PageColumn(x: 400, y: 60)
        let older = [Gmail.collapsedNode(Gmail.first, top), Gmail.collapsedNode(Gmail.second, top),
                     Gmail.collapsedNode(Gmail.third, column)]
        let text = try thread(column, older: older)
        #expect(text.contains(Gmail.third.start))
        #expect(!text.contains(Gmail.first.start) && !text.contains(Gmail.second.start))
    }

    @Test func briefEarlierMessage() throws {
        let column = PageColumn(x: 400)
        let brief = Gmail.wrap(Gmail.row(["me", "Sounds good, thanks!", "Dec 5"], column))
        let text = try thread(column, older: [brief, Gmail.collapsedNode(Gmail.third, column)])
        #expect(text.contains("Sounds good, thanks!"))
    }

    @Test func dateDividerBetweenMessages() throws {
        let column = PageColumn(x: 400)
        let older = [Gmail.collapsedNode(Gmail.first, column), Gmail.collapsedNode(Gmail.second, column),
                     Gmail.wrap([column.text("Dec 12")])]
        let text = try thread(column, older: older)
        #expect(text.contains(Gmail.second.start))
    }
}
