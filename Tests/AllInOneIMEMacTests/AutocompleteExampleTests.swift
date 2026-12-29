import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

struct AutocompleteExampleTimelineTests {
    static let timeline = AutocompleteExampleTimeline(letters: 7)
    static let moments = stride(from: 0, to: timeline.length, by: 0.01).map(timeline.moment)

    @Test func itTypesPausesSuggestsPressesTabAndTakesTheText() {
        let line = Self.timeline
        #expect(line.moment(at: 0) == AutocompleteExampleMoment(typedLetters: 0))
        #expect(line.moment(at: AutocompleteExampleTimeline.beforeTyping + 0.01).typedLetters == 1)
        #expect(line.moment(at: line.suggestionStarts - 0.01).typedLetters == 7)
        #expect(!line.moment(at: line.suggestionStarts - 0.01).suggestionShown)
        #expect(line.moment(at: line.pressStarts - 0.01).suggestionOpacity == 1)
        #expect(!line.moment(at: line.pressStarts - 0.01).keyPressed)
        #expect(line.moment(at: line.pressStarts + 0.01).keyPressed)
        #expect(line.moment(at: line.taken + 0.01) == AutocompleteExampleMoment(typedLetters: 7, taken: true))
        #expect(line.moment(at: line.length + 0.01) == line.moment(at: 0.01))
    }

    @Test func nothingGoesBackWithinOneLoop() {
        for (before, after) in zip(Self.moments, Self.moments.dropFirst()) {
            #expect(after.typedLetters >= before.typedLetters && after.typedLetters - before.typedLetters <= 1)
            #expect(after.taken || (!before.taken && after.suggestionOpacity >= before.suggestionOpacity))
            #expect(!after.suggestionShown || (after.typedLetters == 7 && !after.taken))
        }
    }

    @Test func theCaretBlinksOnlyWhileNothingIsTyped() {
        let typing = Self.moments.filter { (1..<7).contains($0.typedLetters) }
        #expect(!typing.isEmpty && typing.allSatisfy(\.caretShown))
        #expect(Self.moments.contains { $0.taken && !$0.caretShown })
    }

    @Test(arguments: [0, 1, 200]) func anyLengthOfTextPlays(_ letters: Int) {
        let line = AutocompleteExampleTimeline(letters: letters)
        #expect(line.moment(at: -1) == line.moment(at: 0))
        #expect(line.moment(at: line.taken).typedLetters == max(letters, 1))
        #expect(line.still.suggestionShown && !line.still.taken)
    }
}

@MainActor
struct HoverOpeningTests {
    static func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func itOpensOverTheIconAndClosesOnlyAwayFromBoth() async {
        let hover = HoverOpening(wait: { _ in })
        hover.pointer(over: .icon, true)
        #expect(!hover.open)
        await Self.settle()
        #expect(hover.open)
        hover.pointer(over: .icon, false)
        hover.pointer(over: .popover, true)
        await Self.settle()
        #expect(hover.open)
        hover.pointer(over: .popover, false)
        await Self.settle()
        #expect(!hover.open)
    }

    @Test func aPointerThatOnlyPassesOpensNothing() async {
        let hover = HoverOpening(wait: { _ in })
        hover.pointer(over: .icon, true)
        hover.pointer(over: .icon, false)
        await Self.settle()
        #expect(!hover.open)
    }

    @Test func closedByAClickAwayItOpensAndClosesAgain() async {
        let hover = HoverOpening(wait: { _ in })
        hover.show()
        hover.pointer(over: .popover, true)
        hover.open = false
        hover.pointer(over: .icon, true)
        await Self.settle()
        #expect(hover.open)
        hover.pointer(over: .icon, false)
        await Self.settle()
        #expect(!hover.open)
    }

    @Test func aClickOnTheIconWhileItIsOpenClosesIt() async {
        var now: TimeInterval = 100
        let hover = HoverOpening(wait: { _ in }, uptime: { now })
        hover.pointer(over: .icon, true)
        await Self.settle()
        #expect(hover.open)
        hover.open = false
        now += 0.1
        hover.show()
        await Self.settle()
        #expect(!hover.open, "the click that closed it opened it again")
        now += HoverOpening.staysClosed
        hover.show()
        #expect(hover.open)
    }
}

@Suite(.serialized, .removesItsScratch)
struct AutocompleteExampleWindowTests {
    static let told: Result<[String: String], Error> = Result {
        let harness = [MagicKeyNamedHarness.shared, CloudAutocompletePlacesHarness.places, CloudAutocompleteSignInHarness.standIns,
                       CloudAutocompleteSignInHarness.flows, child].joined()
        let program = try MagicKeyNamed.compile("AllInOneIME", harness: harness, until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
        let result = try ReviewUI076Process.run(program, try MagicKeyNamed.arguments([]), repository: MagicKeyNamed.repository, timeout: 120)
        guard result.status == 0 else { throw MagicKeyNamed.Failure(description: "the child failed (exit \(result.status)):\n\(result.output)") }
        return ReviewUI076Process.values(result.output)
    }

    static func value(_ key: String) throws -> String { try #require(try told.get()[key], "the child never told \(key)") }

    @Test func nothingRunsWhileItIsClosed() throws {
        #expect(try Self.value("plays.closed") == "0")
        #expect(try #require(Int(try Self.value("plays.open"))) > 3)
        #expect(try Self.value("plays.closedAgain") == "0")
        #expect(try #require(Int(try Self.value("plays.openAgain"))) > 3)
    }

    @Test(arguments: ["on", "off", "offSignedOut"]) func theIconOpensItAndLeavesTheSwitchAlone(_ place: String) throws {
        #expect(try Self.value("\(place).button") == "What Autocomplete (Beta) does|Pause, then press Tab to take the violet text")
        #expect(try Self.value("\(place).opened") == "true")
        #expect(try Self.value("\(place).switchBefore") == (try Self.value("\(place).switchAfter")))
    }

    @Test func theIconDoesNotMoveTheRow() throws {
        #expect(try Self.value("size.with") == (try Self.value("size.without")))
    }

    static let child = #"""

    @MainActor
    enum ExampleChild {
        static var plays = 0

        static func wait(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

        static var popovers: [NSWindow] {
            let found = NSApp.windows.filter { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
            found.forEach { $0.alphaValue = 0 }
            return found
        }

        static func open(_ shown: Shown, _ name: String = "What Autocomplete (Beta) does") {
            shown.window.orderFront(nil)
            _ = shown.press(name)
            PlacesChild.pump(3) { !popovers.isEmpty }
        }

        static func height(_ view: some View) -> String { "\(NSHostingView(rootView: view.fixedSize()).fittingSize.height)" }

        static func playing() {
            let hover = HoverOpening()
            let title = HelpMark(help: FeatureHelp(title: "Title", line: "Line", demo: .autocomplete), clock: { plays += 1; return $0.time(after: $1) }, hover: hover)
            let shown = Shown(title, NSSize(width: 300, height: 100))
            wait(0.5)
            emit("plays.closed", "\(plays)")
            open(shown, "What Title does")
            wait(0.5)
            emit("plays.open", "\(plays)")
            hover.pointer(over: .icon, true)
            hover.pointer(over: .icon, false)
            PlacesChild.pump(3) { popovers.isEmpty }
            wait(0.5)
            plays = 0
            wait(0.5)
            emit("plays.closedAgain", "\(plays)")
            hover.show()
            PlacesChild.pump(3) { !popovers.isEmpty }
            wait(0.5)
            emit("plays.openAgain", "\(plays)")
            shown.close()
        }

        static func row(_ place: Place) {
            PlacesChild.sign(in: place.signedIn)
            _ = PlacesChild.write(place, "en")
            let shown = Shown(WatchedSection(model: PlacesChild.model(place)), NSSize(width: 600, height: 400))
            let button = shown.buttons("What Autocomplete (Beta) does").first
            emit("\(place.name).button", [button.flatMap { Shown.ax($0, "accessibilityLabel") }, button.flatMap { Shown.ax($0, "accessibilityHelp") }]
                .map { $0 as? String ?? "-" }.joined(separator: "|"))
            emit("\(place.name).switchBefore", shown.state)
            open(shown)
            emit("\(place.name).opened", "\(!popovers.isEmpty)")
            emit("\(place.name).switchAfter", shown.state)
            popovers.forEach { $0.close() }
            shown.close()
            wait(0.3)
        }

        static func run() {
            speak("en")
            Platform.current.machineID = PlacesChild.mac
            Platform.current.secrets = .inMemory()
            AutocompleteSwitch.foundAnother = {}
            emit("size.with", height(HelpTitle(title: "Autocomplete (Beta)", help: FeatureHelp(title: "", line: ""))))
            emit("size.without", height(Text("Autocomplete (Beta)")))
            playing()
            for place in PlacesChild.places where ["on", "off", "offSignedOut"].contains(place.name) { row(place) }
        }
    }

    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
        ExampleChild.run()
    }
    fflush(stdout)
    _exit(0)

    """#
}
