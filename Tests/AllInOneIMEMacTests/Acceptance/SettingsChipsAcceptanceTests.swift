import AllInOneIMETestSupport
import Testing

@Suite(.removesItsScratch)
struct SettingsChipsAcceptanceTests {
    private func holds(_ scenario: String, _ argument: String = "-", sourceLocation: SourceLocation = #_sourceLocation) throws {
        try SettingsChipsChild.child.holds(scenario, argument, sourceLocation: sourceLocation)
    }

    @Test(arguments: ["one-chip", "two-lines", "three-lines", "just-fits", "one-point-too-wide", "as-wide-as-the-line"])
    func d1_aChipThatDoesNotFitBeginsANewLine(example: String) throws { try holds("example", example) }

    @Test(arguments: ["wider-first", "wider-in-the-middle", "wider-last"])
    func d1_aChipWiderThanTheWholeWidthGetsALineOfItsOwn(example: String) throws { try holds("example", example) }

    @Test func d1_anUnlimitedWidthGivesOneLine() throws { try holds("example", "unlimited") }

    @Test func d1_noChipsHaveNoSize() throws { try holds("no-chips") }

    @Test(arguments: ["1", "2", "3"])
    func d1_anyChipsKeepTheirOrderAndStayInTheWidth(seed: String) throws { try holds("any-chips", seed) }

    @Test(arguments: ["abcdef a 70 40 bcdaef", "abcdef a 95 40 bcdeaf", "abcdef c 70 40 abdcef", "abcdefghi a 70 70 bcdefgahi"])
    func d2_aDropOnALowerLinePutsTheChipAmongThoseOfThatLine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef e 70 10 aebcdf", "abcdef e 95 10 abecdf", "abcdef d 95 10 abdcef", "abcdefghi h 70 40 abcdhefgi", "abcdefghi i 95 40 abcdeifgh"])
    func d2_aDropOnAHigherLinePutsTheChipAmongThoseOfThatLine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef d 100 40 abcedf", "abcdef f 70 40 abcdfe", "abcdef e 85 40 abcdef", "abcdef a 100 10 bacdef"])
    func d2_aDropOnItsOwnLineMovesItThere(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef a 5 40 bcadef", "abcdef f 5 40 abcfde", "abcdef e 5 10 eabcdf", "abcdefghi b 5 70 acdefbghi"])
    func d2_aDropBeforeTheFirstChipOfALine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef a 400 40 bcdefa", "abcdef e 400 10 abcedf", "abcdefghi a 400 40 bcdefaghi", "abcdefghi i 400 10 abcidefgh"])
    func d2_aDropAfterTheLastChipOfALine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef b 5 90 acbdef", "abcdef b 100 62 acdebf", "abcdef b 400 90 acdefb", "abcdef f 5 600 abcfde",
                      "abcdef f 145 600 abcdef", "abcdefghi a 70 100 bcdefgahi"])
    func d2_aDropBelowAllLinesGoesByThePlaceInTheLastLine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abcdef e 5 -10 eabcdf", "abcdef e 70 -300 aebcdf", "abcdef e 400 -12 abcedf", "abcdef a 400 -300 bcadef",
                      "abcdef a 20 -300 abcdef", "abcdefghi i 100 -1 abicdefgh"])
    func d2_aDropAboveAllLinesGoesByThePlaceInTheFirstLine(drop: String) throws { try holds("drop", drop) }

    @Test(arguments: ["abc a 25 32 abc", "abc a 25 500 abc", "abc a 100 32 bac", "abc c 145 -12 abc", "abc c 145 -500 abc",
                      "abc c 70 -12 acb", "abc b 85 33 abc", "abc b 5 33 bac"])
    func d2_onOneLineAHeightAboveOrBelowItDoesNotCount(drop: String) throws { try holds("drop", drop) }

    @Test func d2_onOneLineItIsTheOlderOrderAtAnyHeight() throws { try holds("one-line") }

    @Test(arguments: ["1", "2", "3"])
    func d2_letGoOnItsOwnPlaceNothingChanges(seed: String) throws { try holds("own-place", seed) }

    @Test func d2_aDropBetweenTwoLinesGoesByThePlaceInOneOfThem() throws { try holds("between") }

    @Test(arguments: ["170", "240", "320"])
    func d3_aListTooLongForOneLineGoesOnAndShowsEveryNameInFull(width: String) throws { try holds("names", width) }

    @Test(arguments: ["1", "2", "3"])
    func d2_onAnyLinesTheDropGoesByItsLineAndTheMiddles(seed: String) throws { try holds("any-lines", seed) }
}
