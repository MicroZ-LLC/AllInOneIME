import AllInOneIMEMac
import Foundation
import Testing

struct GoingBackTests {
    final class App {
        var steps: [String] = []
        var looks = 0
        var comesToFrontAtLook: Int? = 1
        var usedAfter: Int?
        var usedAt: TimeInterval?
        var raises = true
        var timeToRaise: TimeInterval = 0
        var isInFrontAgain = false
        var chosen: [String: Bool] = ["mail": false, "notes": false]
        var stillThere = true
        var takesFocusAtAsk: Int? = 1
        var asks = 0
        var time: TimeInterval = 0
        var timeToAsk: TimeInterval = 0
        var searches = 0
        var pauses: [TimeInterval] = []
        var losesFocusAt: [TimeInterval] = []
        var regainsFocusAfter: TimeInterval?
        private var regainsFocusAt: TimeInterval?
        var leavesFrontAt: TimeInterval?
        var arrivals: [(isInField: Bool, asks: Int, time: TimeInterval)] = []

        private func loseFocus() {
            if let next = losesFocusAt.first, time >= next {
                losesFocusAt.removeFirst()
                takesFocusAtAsk = asks + 1
                regainsFocusAt = regainsFocusAfter.map { time + $0 }
            }
            guard let regained = regainsFocusAt, time >= regained else { return }
            (takesFocusAtAsk, regainsFocusAt) = (asks, nil)
        }

        private var isUsed: Bool { usedAfter.map { steps.count >= $0 } ?? usedAt.map { time >= $0 } ?? false }

        func goBack(to window: String? = "window", tabs: [String] = ["mail"], timeForField: TimeInterval = 0.5,
                    timeToKeep: TimeInterval = 0) async -> GoingBack<String>.Reached {
            await GoingBack<String>(
                isInFront: {
                    self.looks += 1
                    if let left = self.leavesFrontAt, self.time >= left { return false }
                    return self.comesToFrontAtLook.map { self.looks >= $0 } ?? false
                },
                isUsedMeanwhile: { self.isUsed },
                stepsToRaise: { window in
                    [{
                        self.steps.append("raise \(window)")
                        return self.raises
                    }, {
                        self.time += self.timeToRaise
                        return true
                    }, {
                        self.isInFrontAgain = true
                        return true
                    }]
                },
                isChosen: { self.chosen[$0] },
                press: {
                    self.steps.append("press \($0)")
                    self.chosen[$0] = true
                },
                hasFocus: {
                    self.loseFocus()
                    return self.takesFocusAtAsk.map { self.asks >= $0 } ?? false
                },
                findField: {
                    self.searches += 1
                    self.time += self.timeToAsk
                    return self.stillThere ? "field" : nil
                },
                focus: { _ in
                    self.asks += 1
                    self.steps.append("focus")
                },
                now: { self.time },
                pause: {
                    self.pauses.append($0)
                    self.time += $0
                }
            ).go(to: window, tabs: tabs, timeForField: timeForField, timeToKeep: timeToKeep) {
                self.arrivals.append(($0, self.asks, self.time))
            }
        }
    }

    @Test func theWindowThenItsTabsThenTheField() async {
        let app = App()
        app.comesToFrontAtLook = 3
        #expect(await app.goBack(tabs: ["mail", "notes"]) == .field)
        #expect(app.steps == ["raise window", "press mail", "press notes", "focus"])
    }

    @Test func itSaysThatItIsThereBeforeItKeepsTheFocusAndEachTimeItGotItBack() async {
        let app = App()
        app.losesFocusAt = [2]
        #expect(await app.goBack(timeToKeep: 5) == .field)
        #expect(app.arrivals.map(\.asks) == [1, 2] && (app.arrivals.first?.time ?? 5) < 1 && app.asks == 2)
        let (window, gone) = (App(), App())
        gone.stillThere = false
        #expect(await window.goBack(timeForField: 0) == .window)
        #expect(await gone.goBack() == .window)
        #expect([app, window, gone].map { $0.arrivals.map(\.isInField) } == [[true, true], [false], [false]])
    }

    @Test func aFocusThatComesBackByItselfIsArrivedAtAgainUnlessTheUserMovedIt() async {
        let (blinked, moved) = (App(), App())
        (blinked.losesFocusAt, blinked.regainsFocusAfter) = ([1, 2], 0.3)
        #expect(await blinked.goBack(timeToKeep: 4) == .field)
        #expect(blinked.asks == 1 && blinked.arrivals.map(\.isInField) == [true, true, true])
        (moved.losesFocusAt, moved.regainsFocusAfter, moved.usedAt) = ([1], 0.3, 1.2)
        #expect(await moved.goBack(timeToKeep: 4) == .field)
        #expect(moved.asks == 1 && moved.arrivals.count == 1)
    }

    @Test func whatIsNotReachedOrLeftAgainIsNotArrivedAt() async {
        let (behind, used) = (App(), App())
        behind.comesToFrontAtLook = nil
        used.usedAfter = 1
        #expect(await behind.goBack() == .nowhere && behind.arrivals.isEmpty)
        #expect(await used.goBack() != .nowhere && used.arrivals.isEmpty)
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
        #expect(await app.goBack(timeForField: 2) == .window)
        #expect(app.asks == 3)
    }

    @Test func withoutAFieldToFindTheWindowIsAllThereIs() async {
        let app = App()
        #expect(await app.goBack(timeForField: 0) == .window)
        #expect(app.asks == 0)
        let gone = App()
        (gone.raises, gone.stillThere) = (false, false)
        #expect(await gone.goBack() == .app)
    }

    @Test func anAppThatDoesNotComeToTheFrontIsLeftAsItIs() async {
        let app = App()
        app.comesToFrontAtLook = nil
        #expect(await app.goBack() == .nowhere)
        #expect(app.steps.isEmpty && app.time >= GoingBack<String>.timeForApp && app.time < GoingBack<String>.timeForApp + 0.2)
    }

    @Test func aSlowSearchThatFindsNothingEndsInTimeAndLeavesTheAppHalfOfIt() async {
        let app = App()
        (app.takesFocusAtAsk, app.stillThere, app.timeToAsk) = (nil, false, 0.9)
        #expect(await app.goBack(timeForField: 6) == .window)
        #expect(app.time < 7 && app.searches == 4)
        #expect(app.pauses.allSatisfy { abs($0 - 0.9) < 0.001 })
    }

    @Test func theSearchEndsOnceTheUserTypesOrClicks() async {
        let app = App()
        (app.takesFocusAtAsk, app.stillThere, app.usedAfter) = (nil, false, 2)
        #expect(await app.goBack(timeForField: 6) == .window)
        #expect(app.searches == 0 && app.pauses.isEmpty)
    }

    @Test func aWindowThatIsSlowToRaiseIsLeftOnceTheUserTypesOrClicks() async {
        let app = App()
        (app.timeToRaise, app.usedAt) = (0.4, 0.2)
        #expect(await app.goBack(timeForField: 6) == .app)
        #expect(!app.isInFrontAgain && app.steps == ["raise window"])
    }

    @Test func aFieldFoundAfterTheUserTypedOrClickedIsNotGivenTheFocus() async {
        let app = App()
        (app.timeToAsk, app.usedAt) = (0.4, 0.2)
        #expect(await app.goBack(tabs: [], timeForField: 6) == .window)
        #expect(app.searches == 1 && app.steps == ["raise window"])
    }

    @Test(arguments: [(0, []), (1, ["raise window"]), (2, ["raise window", "press mail"])] as [(Int, [String])])
    func nothingMoreHappensOnceTheUserTypesOrClicks(after steps: Int, done: [String]) async {
        let app = App()
        app.usedAfter = steps
        #expect(await app.goBack(tabs: ["mail", "notes"]) == (steps < 2 ? .app : .window))
        #expect(app.steps == done)
    }

    @Test func aFieldThatLosesTheFocusAgainIsGivenItBack() async {
        let app = App()
        app.losesFocusAt = [1]
        #expect(await app.goBack(timeToKeep: 3) == .field)
        #expect(app.asks == 2 && app.time >= 3 && app.time < 3.5)
        let unwatched = App()
        unwatched.losesFocusAt = [1]
        #expect(await unwatched.goBack() == .field)
        #expect(unwatched.asks == 1 && unwatched.time < 1)
    }

    @Test func aClickThatIsKnownOnlyHalfASecondLaterKeepsTheFocusItMoved() async {
        let app = App()
        (app.losesFocusAt, app.usedAt) = ([1], 1.5)
        #expect(await app.goBack(timeToKeep: 5) == .field)
        #expect(app.asks == 1 && app.time < 2)
    }

    @Test func anAppThatKeepsTakingTheFocusAwayIsLeftAloneInTheEnd() async {
        let app = App()
        app.losesFocusAt = [0.5, 1.5, 2.5, 3.5, 4.5]
        #expect(await app.goBack(timeToKeep: 5) == .window)
        #expect(app.asks == 4)
    }

    @Test func theFocusIsNotGivenBackOnceTheUserGoesOnElsewhere() async {
        let used = App()
        (used.losesFocusAt, used.usedAt) = ([1], 0.5)
        #expect(await used.goBack(timeToKeep: 3) == .field)
        #expect(used.asks == 1 && used.time < 1)
        let left = App()
        (left.losesFocusAt, left.leavesFrontAt) = ([1], 0.5)
        #expect(await left.goBack(timeToKeep: 3) == .field)
        #expect(left.asks == 1 && left.time < 1)
    }
}
