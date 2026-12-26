import AllInOneIMEMac
import Testing

struct GoingBackTests {
    final class App {
        var steps: [String] = []
        var looks = 0
        var comesToFrontAtLook: Int? = 1
        var usedAfter: Int?
        var raises = true
        var chosen: [String: Bool] = ["mail": false, "notes": false]
        var stillThere = true
        var takesFocusAtAsk: Int? = 1
        var asks = 0

        private var isUsed: Bool { usedAfter.map { steps.count >= $0 } ?? false }

        func goBack(to window: String? = "window", tabs: [String] = ["mail"], looksForField: Int = 5) async -> GoingBack<String>.Reached {
            await GoingBack<String>(
                isInFront: {
                    self.looks += 1
                    return self.comesToFrontAtLook.map { self.looks >= $0 } ?? false
                },
                isUsedMeanwhile: { self.isUsed },
                raise: {
                    self.steps.append("raise \($0)")
                    return self.raises
                },
                isChosen: { self.chosen[$0] },
                press: {
                    self.steps.append("press \($0)")
                    self.chosen[$0] = true
                },
                hasFocus: { self.takesFocusAtAsk.map { self.asks >= $0 } ?? false },
                askForFocus: {
                    guard self.stillThere else { return false }
                    self.asks += 1
                    self.steps.append("focus")
                    return true
                },
                pause: { await Task.yield() }
            ).go(to: window, tabs: tabs, looksForField: looksForField)
        }
    }

    @Test func theWindowThenItsTabsThenTheField() async {
        let app = App()
        app.comesToFrontAtLook = 3
        #expect(await app.goBack(tabs: ["mail", "notes"]) == .field)
        #expect(app.steps == ["raise window", "press mail", "press notes", "focus"])
    }

    @Test func aTabThatIsChosenOrGoneIsLeftAlone() async {
        let app = App()
        app.chosen = ["mail": true]
        #expect(await app.goBack(tabs: ["mail", "closed"]) == .field)
        #expect(app.steps == ["raise window", "focus"])
    }

    @Test func aFieldThatHasTheFocusIsNotAskedAgain() async {
        let app = App()
        app.takesFocusAtAsk = 0
        #expect(await app.goBack(to: nil, tabs: []) == .field)
        #expect(app.steps.isEmpty)
    }

    @Test func aFieldThatNeverTakesTheFocusIsAskedThreeTimesAtMost() async {
        let app = App()
        app.takesFocusAtAsk = nil
        #expect(await app.goBack(looksForField: 20) == .window)
        #expect(app.asks == 3)
    }

    @Test func withoutAFieldToFindTheWindowIsAllThereIs() async {
        let app = App()
        #expect(await app.goBack(looksForField: 0) == .window)
        #expect(app.asks == 0)
        let gone = App()
        (gone.raises, gone.stillThere) = (false, false)
        #expect(await gone.goBack() == .app)
    }

    @Test func anAppThatDoesNotComeToTheFrontIsLeftAsItIs() async {
        let app = App()
        app.comesToFrontAtLook = nil
        #expect(await app.goBack() == .nowhere)
        #expect(app.steps.isEmpty && app.looks == GoingBack<String>.looksForApp)
    }

    @Test(arguments: [(0, []), (1, ["raise window"]), (2, ["raise window", "press mail"])] as [(Int, [String])])
    func nothingMoreHappensOnceTheUserTypesOrClicks(after steps: Int, done: [String]) async {
        let app = App()
        app.usedAfter = steps
        #expect(await app.goBack(tabs: ["mail", "notes"]) == (steps == 0 ? .app : .window))
        #expect(app.steps == done)
    }
}
