import AllInOneIMETestSupport
import Testing

@Suite(.removesItsScratch)
struct RecentInputAcceptanceTests {
    private func holds(_ scenario: String, _ argument: String = "-", sourceLocation: SourceLocation = #_sourceLocation) throws {
        try RecentInputChild.child.holds(scenario, argument, sourceLocation: sourceLocation)
    }

    @Test(arguments: ["button", "wheel", "key", "move"])
    func a1_aKindIsUsedWhenTheCounterOfOneOfItsEventsIsBelow(kind: String) throws { try holds("kind", kind) }

    @Test func a1_keyReleasesAndModifiersAreNoneOfTheKinds() throws { try holds("other-events") }

    @Test func a1_oneOfTheKindsAskedForIsEnough() throws { try holds("several") }

    @Test func a1_secondsSinceKeyIsTheCounterOfKeyPresses() throws { try holds("since-key") }

    @Test func a1_theProgramsOwnRecordsNeverAddAYes() throws { try holds("own-records") }

    @Test(arguments: ["key", "modifier"])
    func a2_oneMissChangesNothing(event: String) throws { try holds("one-miss", event) }

    @Test(arguments: ["key,key", "modifier,modifier", "key,modifier", "modifier,key"])
    func a2_twoMissesInARowTurnThePointerWatchOnOnce(events: String) throws { try holds("two-misses", events) }

    @Test(arguments: ["key", "modifier"])
    func a2_aRightCounterInBetweenStartsTheCountAgain(event: String) throws { try holds("right-between", event) }

    @Test(arguments: ["key", "modifier"])
    func a2_anEventIsComparedWithTheCounterOfItsOwnKind(event: String) throws { try holds("own-counter", event) }

    @Test(arguments: ["key", "modifier"])
    func a2_aMissIsACounterMoreThanOneSecondOlderThanTheEvent(event: String) throws { try holds("older", event) }

    @Test func a3_aKindOfWhichNothingIsKnownIsNotUsed() throws { try holds("nothing-known") }

    @Test(arguments: ["button", "wheel", "key"])
    func a3_aKindIsUsedFromTheTimeItWasSeen(kind: String) throws { try holds("seen", kind) }

    @Test func a3_aKeyPressHandedOverCountsFromItsOwnTime() throws { try holds("key-press") }

    @Test func a3_theLastKeyPressIsTheNewestOneKnown() throws { try holds("last-key") }

    @Test func a3_secondsSinceKeyIsTheCounterWhereThatIsSmaller() throws { try holds("smaller-counter") }

    @Test func a3_aModifierAloneIsNoKeyPress() throws { try holds("modifier") }

    @Test func a4_aPointerThatStayedDidNotMove() throws { try holds("pointer-stayed") }

    @Test func a4_aPointerThatIsElsewhereNowMoved() throws { try holds("pointer-moved") }

    @Test func a4_aPointerWhosePlacesAtTheKeyEventsDifferMoved() throws { try holds("pointer-moved-between") }

    @Test func a4_withNoKeyEventInThatTimeThePointerDidNotMove() throws { try holds("no-key-in-time") }

    @Test func a4_onlyTheKeyEventsOfThatTimeCount() throws { try holds("only-that-time") }

    @Test func a4_aPointerMovedWhileAModifierWasHeldMoved() throws { try holds("held-modifier") }

    @Test func a4_aMoveIsKnownAfterSixMoreKeyPresses() throws { try holds("long-typing", "6") }

    @Test(arguments: ["12", "40"])
    func a4_aMoveIsKnownHoweverManyKeyPressesFollowInThatTime(presses: String) throws { try holds("long-typing", presses) }

    @Test(arguments: ["key", "modifier"])
    func a5_aRightCounterEndsTheProgramsOwnTimesAtOnce(event: String) throws { try holds("right-again", event) }

    @Test func a5_theCountersCanStandStillAgain() throws { try holds("stops-again") }

    @Test(arguments: ["tap", "tap-event", "repeat"])
    func a6_anEventThatMacOSHasNotCountedYetIsNeverCompared(event: String) throws { try holds("never-compared", event) }

    @Test(arguments: ["tap", "tap-event", "repeat"])
    func a6_aKeyPressThatIsNotComparedIsStillTheLastKey(event: String) throws { try holds("last-key-uncounted", event) }

    @Test(arguments: ["key", "modifier"])
    func a6_theAppsOtherEventsAreCompared(event: String) throws { try holds("app-events", event) }

    @Test func a7_manyTasksAskAndTellWhileTheMainThreadWaits() throws { try holds("threads") }

    @Test func a7_theAppsOwnInstanceAnswersWhileTheMainThreadWaits() throws { try holds("shared") }
}
