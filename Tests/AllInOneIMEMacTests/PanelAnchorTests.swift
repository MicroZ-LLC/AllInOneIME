import AllInOneIMEMac
import CoreGraphics
import Testing

struct PanelAnchorTests {
    let screens = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
    let window = CGRect(x: 100, y: 80, width: 1200, height: 780)
    let page = CGRect(x: 100, y: 80, width: 1200, height: 690)
    let line = CGRect(x: 640, y: 420, width: 12, height: 18)

    final class Client {}
    let client = Client(), other = Client()

    func field(_ client: Client, app: String? = "com.google.Chrome", session: Int = 1) -> PanelAnchor.Field {
        PanelAnchor.Field(client: ObjectIdentifier(client), app: app, session: session)
    }

    var pageCorner: CGRect { CGRect(x: page.minX, y: page.maxY, width: 0, height: 0) }

    @Test func aRectToTrustIsUsedAsItIs() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        var asked = 0
        let placed = memory.place(line, screens: screens) {
            asked += 1
            return nil
        }
        #expect(placed == PanelAnchor.Placement(rect: line, source: .field) && !placed.reasks)
        #expect(asked == 0 && memory.last == line)
    }

    @Test func whatIsNotARectToTrust() {
        #expect(PanelAnchor.trusted(line, screens: screens))
        #expect(PanelAnchor.trusted(CGRect(x: 640, y: 420, width: 0, height: 18), screens: screens))
        #expect(!PanelAnchor.trusted(.zero, screens: screens))
        #expect(!PanelAnchor.trusted(CGRect(x: 640, y: 420, width: 12, height: 0), screens: screens))
        #expect(!PanelAnchor.trusted(CGRect(x: 0, y: 0, width: 1, height: 18), screens: screens))
        #expect(!PanelAnchor.trusted(CGRect(x: CGFloat.nan, y: 420, width: 0, height: 18), screens: screens))
        #expect(!PanelAnchor.trusted(pageCorner, screens: screens, window: window, page: page))
        #expect(!PanelAnchor.trusted(CGRect(x: page.minX, y: page.maxY - 18, width: 1, height: 18), screens: screens, page: page))
        #expect(!PanelAnchor.trusted(CGRect(x: window.minX + 1, y: window.maxY - 17, width: 1, height: 18), screens: screens, window: window))
        #expect(PanelAnchor.trusted(line, screens: screens, window: window, page: page))
        #expect(PanelAnchor.trusted(CGRect(x: 5000, y: 420, width: 0, height: 18), screens: []))
    }

    @Test func aLineHighOnTheWindowsLeftEdgeNearItsTopIsNotTrusted() {
        let docs = CGRect(x: window.minX, y: window.maxY - 110, width: 1, height: 18)
        #expect(PanelAnchor.trusted(docs, screens: screens), "no window known: as before")
        #expect(!PanelAnchor.trusted(docs, screens: screens, window: window))
        #expect(PanelAnchor.trusted(CGRect(x: window.minX, y: window.maxY - 400, width: 1, height: 18), screens: screens, window: window))
        #expect(PanelAnchor.trusted(CGRect(x: window.minX + 24, y: window.maxY - 110, width: 1, height: 18), screens: screens, window: window))

        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        var asked = 0
        memory.learnWindow {
            asked += 1
            return (window, false)
        }
        memory.learnWindow {
            asked += 1
            return (window, false)
        }
        #expect(asked == 1 && memory.window == window, "once in a field")
        memory.place(line, screens: screens) { nil }
        let placed = memory.place(docs, screens: screens) { nil }
        #expect(placed == PanelAnchor.Placement(rect: line, source: .last) && placed.reasks)
        memory.enter(field(other))
        memory.learnWindow {
            asked += 1
            return (nil, true)
        }
        #expect(asked == 2 && memory.window == nil && memory.accessibilityGivenUp)
    }

    @Test func aRectOnTheScreensLeftEdgeIsNotTrusted() {
        let screen = [CGRect(x: 0, y: 0, width: 1470, height: 956)]
        let right = CGRect(x: 397, y: 325, width: 1, height: 17), corner = CGRect(x: 0, y: 817, width: 1, height: 18)
        #expect(PanelAnchor.trusted(right, screens: screen))
        #expect(!PanelAnchor.trusted(corner, screens: screen))
        let two = [CGRect(x: -1920, y: 0, width: 1920, height: 1080)] + screen
        #expect(!PanelAnchor.trusted(CGRect(x: -1920, y: 900, width: 1, height: 18), screens: two))

        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        memory.place(right, screens: screen) { nil }
        #expect(memory.place(corner, screens: screen) { nil } == PanelAnchor.Placement(rect: right, source: .last))
    }

    @Test func theEdgesDontCountWhereTheFieldTellsItsMarkedText() {
        let screen = [CGRect(x: 0, y: 0, width: 1470, height: 956)]
        let lineStart = CGRect(x: 0, y: 817, width: 1, height: 18)
        #expect(!PanelAnchor.trusted(lineStart, screens: screen))
        #expect(PanelAnchor.trusted(lineStart, screens: screen, edges: false))
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        #expect(memory.place(lineStart, screens: screen, edges: false) { nil } == PanelAnchor.Placement(rect: lineStart, source: .field))
    }

    @Test func accessibilityWithNoCaretIsNotAskedAgainInTheField() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        var asked = 0
        for _ in 0..<3 {
            memory.place(pageCorner, screens: screens) {
                asked += 1
                return PanelAnchor.Accessibility(caret: nil, window: window)
            }
        }
        #expect(asked == 1 && memory.accessibilityGivenUp)
    }

    @Test func aRectOffEveryScreenIsNotTrusted() {
        let off = CGRect(x: 5000, y: 3000, width: 0, height: 18)
        #expect(!PanelAnchor.trusted(off, screens: screens))
        #expect(PanelAnchor.trusted(CGRect(x: -800, y: 300, width: 0, height: 18), screens: screens + [CGRect(x: -1920, y: 0, width: 1920, height: 1080)]))
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        let placed = memory.place(off, screens: screens) { nil }
        #expect(placed == PanelAnchor.Placement(rect: off, source: .told) && placed.reasks)
        #expect(memory.last == nil)
    }

    @Test func aZeroRectAtTheWindowsTopLeftUsesAccessibilitysCaret() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        memory.place(line, screens: screens) { nil }
        let caret = CGRect(x: 652, y: 420, width: 0, height: 18)
        let corner = CGRect(x: window.minX, y: window.maxY, width: 0, height: 0)
        let placed = memory.place(corner, screens: screens) {
            PanelAnchor.Accessibility(caret: caret, window: window, page: page)
        }
        #expect(placed == PanelAnchor.Placement(rect: caret, source: .accessibility) && placed.reasks)
        #expect(memory.window == window && memory.page == page)
        #expect(memory.place(pageCorner, screens: screens) { PanelAnchor.Accessibility(caret: pageCorner, window: window) }.source == .last)
        let elsewhere = CGRect(x: 1350, y: 420, width: 0, height: 18)
        #expect(memory.place(pageCorner, screens: screens) { PanelAnchor.Accessibility(caret: elsewhere, window: window) }.source == .last)
        var fresh = PanelAnchor.Memory()
        fresh.enter(field(client))
        #expect(fresh.place(pageCorner, screens: screens) { PanelAnchor.Accessibility(caret: caret) }.source == .told)
    }

    @Test func noCaretFromAccessibilityUsesTheLastRectToTrust() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        memory.place(line, screens: screens) { nil }
        #expect(memory.place(pageCorner, screens: screens) { nil } == PanelAnchor.Placement(rect: line, source: .last))
        let placed = memory.place(pageCorner, screens: screens) { PanelAnchor.Accessibility(window: window, page: page) }
        #expect(placed == PanelAnchor.Placement(rect: line, source: .last) && placed.reasks)
        let high = CGRect(x: page.minX, y: page.maxY - 18, width: 0, height: 18)
        #expect(memory.place(high, screens: screens) { nil }.source == .last)
    }

    @Test func aRectToTrustToldWhenAskedAgainReplacesTheFallback() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        memory.place(line, screens: screens) { nil }
        let next = CGRect(x: 40, y: 380, width: 12, height: 18)
        #expect(memory.place(pageCorner, screens: screens) { nil }.rect == line)
        #expect(memory.reasked(pageCorner, screens: screens) == nil)
        #expect(memory.reasked(next, screens: screens) == next)
        #expect(memory.last == next)
        #expect(memory.place(.zero, screens: screens) { nil } == PanelAnchor.Placement(rect: next, source: .last))
    }

    @Test func anotherFieldForgetsTheLastRect() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        memory.place(line, screens: screens) { PanelAnchor.Accessibility(window: window, page: page) }
        memory.place(pageCorner, screens: screens) { PanelAnchor.Accessibility(window: window, page: page) }
        memory.enter(field(client))
        #expect(memory.last == line && memory.page == page)
        for next in [field(other), field(client, app: "com.apple.Notes"), field(client, session: 2)] {
            var copy = memory
            copy.enter(next)
            #expect(copy.last == nil && copy.window == nil && copy.page == nil)
            #expect(copy.place(pageCorner, screens: screens) { nil } == PanelAnchor.Placement(rect: pageCorner, source: .told))
        }
        memory.forget()
        #expect(memory.last == nil && memory.field == nil)
    }

    @Test func accessibilityTimedOutIsNotAskedAgainInTheField() {
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        var asked = 0
        func read() -> PanelAnchor.Accessibility? {
            asked += 1
            return PanelAnchor.Accessibility(timedOut: true)
        }
        #expect(memory.place(pageCorner, screens: screens, accessibility: read).source == .told)
        #expect(memory.place(pageCorner, screens: screens, accessibility: read).source == .told)
        #expect(asked == 1 && memory.accessibilityGivenUp)
        memory.enter(field(client, session: 2))
        #expect(!memory.accessibilityGivenUp)
    }

    @Test func theHarnesssHiddenInputAtThePagesCorner() {
        let screen = [CGRect(x: 0, y: 0, width: 1280, height: 720)]
        let web = CGRect(x: 40, y: 440, width: 520, height: 208), window = CGRect(x: 40, y: 440, width: 520, height: 240)
        let caret = CGRect(x: 40, y: 648, width: 0, height: 0), marked = CGRect(x: 40, y: 633, width: 1, height: 15)
        var memory = PanelAnchor.Memory()
        memory.enter(field(client))
        #expect(memory.place(caret, screens: screen) { PanelAnchor.Accessibility(window: window, page: web) }.source == .told)
        #expect(memory.place(marked, screens: screen) { nil }.source == .told)
        #expect(memory.reasked(marked, screens: screen) == nil)
        let line = CGRect(x: 57, y: 607, width: 1, height: 16)
        #expect(memory.reasked(line, screens: screen) == line)
    }

    @Test func accessibilitysRectsInAppKitsCoordinates() {
        #expect(PanelAnchor.appKit(CGRect(x: 640, y: 100, width: 0, height: 18), top: 900) == CGRect(x: 640, y: 782, width: 0, height: 18))
    }
}
