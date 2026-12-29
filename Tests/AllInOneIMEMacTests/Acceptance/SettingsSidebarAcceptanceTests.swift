import Foundation
import Testing

@Suite(.serialized)
struct SettingsSidebarAcceptanceTests {
    typealias Values = [String: String]

    private static let told: Result<Values, Error> = Result {
        let executable = try MagicKeyOnlyOneChild.compile(SettingsSidebarGlassHarness.swift + SettingsSidebarHarness.swift, name: "settings-sidebar")
        let result = try ReviewUI076Process.run(executable, [], repository: MagicKeyOnlyOneChild.repository, timeout: 180)
        guard result.status == 0 else {
            throw MagicKeyOnlyOneChild.Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))")
        }
        return ReviewUI076Process.values(result.output)
    }

    static func report() throws -> Values { try told.get() }

    static func expect(_ wanted: Values, at step: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        MagicKeyOnlyOneAcceptanceTests.expect(wanted, at: step, in: try report(), sourceLocation: sourceLocation)
    }

    static let full = ["look": "full", "choice": "full", "title": "Show icons only"]
    static let compact = ["look": "compact", "choice": "compact", "title": "Show names"]

    @Test func theNamesShowUntilTheOwnerChoosesTheIconsAndTheToggleSwitchesBetweenThem() throws {
        try Self.expect(Self.full.merging(["stored": "nothing"]) { $1 }, at: "new")
        try Self.expect(Self.compact.merging(["stored": "true"]) { $1 }, at: "toggled")
        try Self.expect(Self.full.merging(["stored": "false"]) { $1 }, at: "toggledTwice")
    }

    @Test func theChoiceIsReadBackFromUserDefaultsAtTheNextLaunch() throws {
        try Self.expect(Self.compact, at: "kept")
        try Self.expect(Self.compact.merging(["stored": "true"]) { $1 }, at: "nextLaunch")
        try Self.expect(Self.full.merging(["stored": "false"]) { $1 }, at: "launchAfter")
    }

    @Test func theChoiceIsNeverInTheConfigFile() throws {
        try Self.expect(["untouched": "true", "stored": "true"], at: "config")
        let sources = Cleanup079MacText.repository.appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(atPath: sources.path)).compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }
        let naming = try files.filter { try String(contentsOf: sources.appendingPathComponent($0), encoding: .utf8).contains("settingsSidebarCompact") }
        #expect(naming == ["AllInOneIME/SettingsSidebar.swift"], "\(naming)")
    }

    @Test func aSearchOpensTheSidebarAndItStaysFullWhileSomethingIsTyped() throws {
        for step in ["opened", "typed", "leftTyped"] {
            try Self.expect(["look": "full", "choice": "compact", "stored": "true"], at: "compact.\(step)")
        }
        try Self.expect(["query": "font"], at: "compact.leftTyped")
    }

    @Test(arguments: ["cleared", "leftEmpty", "ended", "endedEmpty", "picked", "pickedEmpty"])
    func theSidebarGoesBackToTheIconsWhenTheSearchIsOver(_ way: String) throws {
        try Self.expect(Self.compact.merging(["stored": "true", "query": ""]) { $1 }, at: "compact.\(way)")
    }

    @Test(arguments: ["opened", "typed", "leftTyped", "cleared", "leftEmpty", "ended", "endedEmpty", "picked", "pickedEmpty"])
    func noSearchShrinksASidebarWhoseOwnerChoseTheNames(_ way: String) throws {
        try Self.expect(Self.full.merging(["stored": "nothing"]) { $1 }, at: "full.\(way)")
    }

    @Test(arguments: ["compact", "full"], ["toggledTyped", "toggledEmpty"])
    func theToggleDuringASearchClearsItAndShrinks(_ choice: String, _ way: String) throws {
        guard choice == "compact" || way == "toggledTyped" else { return }
        try Self.expect(Self.compact.merging(["stored": "true", "query": ""]) { $1 }, at: "\(choice).\(way)")
    }

    @Test func theTitleBarsToggleSitsRightOfTheTrafficLightsAndSaysWhatItDoes() throws {
        try Self.expect(["toggle": "Show icons only", "tip": "Show icons only", "toggleRightOfTheLights": "true", "look": "full"], at: "opened")
        try Self.expect(["toggle": "Show names", "tip": "Show names", "look": "compact"], at: "pressed")
        try Self.expect(["look": "full"], at: "pressedAgain")
    }

    @Test func controlCommandSSwitchesToo() throws {
        try Self.expect(["taken": "true", "look": "compact"], at: "shortcut")
        try Self.expect(["look": "full"], at: "shortcutAgain")
    }

    @Test func theIconsAre76PointsWideTheNames230AndTheWindowKeepsItsSize() throws {
        let window = try #require(try Self.report()["opened.window"])
        for (step, width) in [("opened", "230.0"), ("pressed", "76.0"), ("pressedAgain", "230.0"), ("shortcut", "76.0"), ("shortcutAgain", "230.0")] {
            try Self.expect(["width": width, "window": window, "collapsed": "false"], at: step)
        }
    }

    @Test func theNamesCanBeDraggedBetween200And280AndTheIconsNotAtAll() throws {
        for (step, width) in [("dragged", "262.0"), ("draggedWide", "280.0"), ("draggedNarrow", "200.0"), ("draggedShut", "200.0"), ("compactDragged", "76.0")] {
            try Self.expect(["width": width, "collapsed": "false"], at: step)
        }
    }

    @Test func aDraggedWidthComesBackAfterARoundTrip() throws {
        let window = try #require(try Self.report()["opened.window"])
        try Self.expect(["width": "76.0", "window": window], at: "roundTripCompact")
        try Self.expect(["width": "262.0", "window": window], at: "roundTrip")
    }

    @Test func theSidebarCannotBeCollapsedAway() throws {
        try Self.expect(["width": "262.0", "collapsed": "false"], at: "systemToggle")
        try Self.expect(["width": "76.0", "collapsed": "false"], at: "systemToggleCompact")
    }

    @Test func everyIconSaysItsPagesNameItsProblemAndItsUpdates() throws {
        let report = try Self.report()
        let pages = try #require(report["pages"]).components(separatedBy: "\n")
        let labels = try #require(report["rows.compact.labels"]).components(separatedBy: "\n")
        let tips = try #require(report["rows.compact.tips"]).components(separatedBy: "\n")
        #expect(pages == ["Typing", "AI", "Commands", "Privacy", "General"])
        let named = try #require(report["rows.full.labels"]).components(separatedBy: "\n")
        for page in pages { try #require(named.contains { $0.hasPrefix(page) }, "the rows can't be read at all: \(named)") }
        for page in pages {
            #expect(labels.contains { $0 == page || $0.hasPrefix(page + ": ") }, "VoiceOver doesn't hear \(page): \(labels)")
            #expect(tips.contains(page), "\(page) has no tooltip: \(tips)")
        }
        #expect(labels.contains { $0.contains("Has a problem") || $0.contains("Has a warning") }, "\(labels)")
        #expect(labels.contains { $0.range(of: #"\d+ updates?$"#, options: .regularExpression) != nil }, "\(labels)")
    }

    @Test func theDotAndTheCountAreDrawnOnTheIcon() throws {
        try Self.expect(["same": "true", "dot": "true", "count": "true", "countChanges": "true", "dotBesideTheCount": "true"], at: "draws")
    }

    @Test func theMagnifyingGlassOpensTheFullSidebarWithTheFieldFocused() throws {
        try Self.expect(["fieldWhileCompact": "false", "focused": "true", "query": "f"], at: "search")
        try Self.expect(["look": "full", "width": "230.0"], at: "search.clicked")
        try Self.expect(["look": "full", "width": "230.0"], at: "search.typed")
    }

    @Test func escLeavingTheEmptyFieldAndPickingAPageGoBackToTheIcons() throws {
        try Self.expect(["queryAfterEsc": "", "pickedAnother": "true"], at: "search")
        for step in ["escaped", "escapedEmpty", "leftEmpty", "picked"] {
            try Self.expect(["look": "compact", "width": "76.0"], at: "search.\(step)")
        }
    }
}
