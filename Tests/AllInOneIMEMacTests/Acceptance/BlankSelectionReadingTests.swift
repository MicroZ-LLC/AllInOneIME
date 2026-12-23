import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

@MainActor
struct BlankSelectionReadingTests {
    struct Place: Sendable, CustomTestStringConvertible {
        let before: String
        let selected: String
        let after: String

        init(_ before: String, _ selected: String, _ after: String) {
            (self.before, self.selected, self.after) = (before, selected, after)
        }

        var text: String { before + selected + after }
        var range: NSRange { NSRange(location: (before as NSString).length, length: (selected as NSString).length) }
        var told: Range<Int> { range.location..<NSMaxRange(range) }
        var testDescription: String { "\(told) in \(text.debugDescription)" }
    }

    nonisolated static let profiles = HostProfile.allCases.filter { $0 != .tellsnothing }
    nonisolated static let blanks = [Place("Hello\n", "\n", "Bye"), Place("", "\n\n", "Bye"), Place("Hello", " ", "Bye"),
                                     Place("Hello", " \n\t", "Bye"), Place("", "\n", "")]
    nonisolated static let words = [Place("Hello\n\n", "Bye", ""), Place("Hello", " a ", "Bye"), Place("", "a", "")]
    nonisolated static let caret = Place("Hello", "", "Bye")

    func field(_ profile: HostProfile, _ place: Place) -> ProfiledTextClient {
        ProfiledTextClient(profile, text: place.text, selection: place.range)
    }

    func reading(_ client: ProfiledTextClient, mayTellLate: ((_ chromium: Bool) -> Bool)? = nil) -> FieldReading {
        var reading = FieldReading(isTerminal: { _ in false }, secureInputActive: { false },
                                   chromiumApp: { [profile = client.profile] _ in profile.isChromium })
        if let mayTellLate { reading.selectionMayBeUntold = { _, chromium in mayTellLate(chromium) } }
        return reading
    }

    func expectRead(_ place: Place, in profile: HostProfile, sourceLocation: SourceLocation = #_sourceLocation) {
        let client = field(profile, place)
        let read = FieldReading.selection(in: client)
        #expect(read?.text == place.selected && read?.range == place.range, "read: \(String(describing: read))", sourceLocation: sourceLocation)
        let context = reading(client).context(in: client) { _ in [.selectedRange, .selection] }
        #expect(context.read.isSuperset(of: [.selectedRange, .selection]), sourceLocation: sourceLocation)
        #expect(context.selection == Composer.Selection(text: place.selected, range: place.told),
                "told the session: \(String(describing: context.selection))", sourceLocation: sourceLocation)
        #expect(context.selectedRange == place.told, "told the session: \(String(describing: context.selectedRange))", sourceLocation: sourceLocation)
    }

    @Test(arguments: profiles, blanks)
    func aBlankSelectionIsReadWithItsTextAndItsRange(_ profile: HostProfile, _ place: Place) {
        expectRead(place, in: profile)
    }

    @Test(arguments: profiles, words)
    func aSelectionWithTextIsReadAsBefore(_ profile: HostProfile, _ place: Place) {
        expectRead(place, in: profile)
    }

    @Test(arguments: HostProfile.allCases, [nil, false, true] as [Bool?])
    func whetherTheSelectionIsReadAgainAfterTheKeyIsAsBefore(_ profile: HostProfile, _ mayTellLate: Bool?) {
        for place in Self.blanks + Self.words + [Self.caret] {
            let client = field(profile, place)
            var asked: [Bool] = []
            let answer = mayTellLate.map { late in
                { (chromium: Bool) -> Bool in
                    asked.append(chromium)
                    return late
                }
            }
            let context = reading(client, mayTellLate: answer).context(in: client) { _ in [.selection] }
            let hasText = profile != .tellsnothing && place.selected.contains { !$0.isWhitespace }
            #expect(context.selectionFollows == (mayTellLate == true && !hasText), "\(place.testDescription)")
            #expect(asked == (mayTellLate == nil || hasText ? [] : [profile.isChromium]), "\(place.testDescription): \(asked)")
            if place.selected.isEmpty || profile == .tellsnothing {
                #expect(context.selection == nil, "\(place.testDescription): \(String(describing: context.selection))")
            }
        }
    }
}
