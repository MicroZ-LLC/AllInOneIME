import AllInOneIMECore
import Foundation
import Testing

@MainActor
struct BlankSelectionInOwnFieldsAcceptanceTests {
    typealias Place = BlankSelectionReadingTests.Place

    enum Leaving: CaseIterable, Sendable {
        case escape, right, click, commit

        var action: HostCase.Action {
            switch self {
            case .escape: .keys([HostKey(kind: .named("escape"))])
            case .right: .keys([HostKey(kind: .named("right"))])
            case .click: .click(0)
            case .commit: .switchToABC(true)
            }
        }

        func caret(after end: Int) -> Int {
            switch self {
            case .escape, .commit: end
            case .right: end + 1
            case .click: 0
            }
        }
    }

    nonisolated static let ownFields = [HostProfile.nstextview, .webkit, .qt]
    nonisolated static let blanks = [Place("Hello\n", "\n", "Bye"), Place("", "\n\n", "Bye"), Place("Hello", " ", "Bye")]
    nonisolated static let words = [Place("Hello\n\n", "Bye", ""), Place("Hello\n", "\nBye", "")]
    static let typed = "see you on Friday"

    func replay(_ place: Place, _ leaving: Leaving?, on profile: HostProfile, magicKey: String = "~",
                prepare: (HostReplayer) -> Void = { _ in }) -> HostReplayer {
        var scenario = HostCase()
        scenario.source = "\(profile), \(magicKey)"
        scenario.language = .english
        scenario.settings = [(key: "commandTrigger", value: magicKey)]
        (scenario.field.text, scenario.field.selection) = (place.text, place.range)
        let untouched = "\(place.before)[\(place.selected)]\(place.after)"
        let typing: [HostCase.Action] = [.type(magicKey + Self.typed), .expect(.doc(untouched)), .expect(.panel(shown: true))]
        let ending: [HostCase.Action] = leaving.map { [$0.action, .expect(.panel(shown: false)), .expect(.marked(nil))] } ?? []
        scenario.steps = (typing + ending).enumerated().map { HostCase.Step(line: $0.offset + 1, action: $0.element) }
        let replayer = HostReplayer(scenario, profile: profile)
        prepare(replayer)
        replayer.run()
        return replayer
    }

    func expectWordsIn(_ replayer: HostReplayer, _ place: Place, _ leaving: Leaving, magicKey: String = "~",
                       sourceLocation: SourceLocation = #_sourceLocation) {
        let note = "\(replayer.scenario.source)", words = magicKey + Self.typed
        #expect(replayer.failures.isEmpty, "\(note): \(replayer.failures)", sourceLocation: sourceLocation)
        #expect(replayer.client.doc == place.before + words + place.after, "\(note)", sourceLocation: sourceLocation)
        let caret = leaving.caret(after: place.range.location + (words as NSString).length)
        #expect(replayer.client.state.selection == NSRange(location: caret, length: 0), "\(note): the caret", sourceLocation: sourceLocation)
    }

    func expectUntouched(_ replayer: HostReplayer, _ place: Place, _ leaving: Leaving, sourceLocation: SourceLocation = #_sourceLocation) {
        let note = "\(replayer.scenario.source)", client = replayer.client
        #expect(replayer.failures.isEmpty, "\(note): \(replayer.failures)", sourceLocation: sourceLocation)
        #expect(client.doc == place.text, "\(note)", sourceLocation: sourceLocation)
        #expect(client.inserts.isEmpty && client.marks.allSatisfy(\.isEmpty), "\(note): \(client.inserts), \(client.marks)",
                sourceLocation: sourceLocation)
        guard leaving == .escape || leaving == .commit else { return }
        #expect(client.state.selection == place.range, "\(note): the selection", sourceLocation: sourceLocation)
    }

    func expectTheGear(in place: Place, sourceLocation: SourceLocation = #_sourceLocation,
                       leaves: (_ magicKey: String) -> (doc: String, selection: NSRange)) {
        for profile in Self.ownFields {
            for magicKey in ["~", "@"] {
                let replayer = replay(place, nil, on: profile, magicKey: magicKey), expected = leaves(magicKey)
                let note = "\(replayer.scenario.source)", client = replayer.client
                replayer.clickTheGear()
                #expect(replayer.failures.isEmpty, "\(note): \(replayer.failures)", sourceLocation: sourceLocation)
                #expect(replayer.settingsOpened == [nil] && replayer.panel == nil, "\(note): \(replayer.settingsOpened)",
                        sourceLocation: sourceLocation)
                #expect(client.doc == expected.doc, "\(note)", sourceLocation: sourceLocation)
                #expect(client.state.selection == expected.selection, "\(note): the selection", sourceLocation: sourceLocation)
            }
        }
    }

    @Test(arguments: blanks, Leaving.allCases)
    func theWordsTypedWhereOnlyBlanksAreSelectedGoIn(_ place: Place, _ leaving: Leaving) {
        for profile in Self.ownFields {
            for magicKey in ["~", "@"] {
                expectWordsIn(replay(place, leaving, on: profile, magicKey: magicKey), place, leaving, magicKey: magicKey)
            }
        }
    }

    @Test(arguments: words, Leaving.allCases)
    func theWordsTypedWhereAWordIsSelectedDoNotGoInAndItStays(_ place: Place, _ leaving: Leaving) {
        for profile in Self.ownFields {
            for magicKey in ["~", "@"] { expectUntouched(replay(place, leaving, on: profile, magicKey: magicKey), place, leaving) }
        }
    }

    @Test(arguments: blanks)
    func theGearPutsTheWordsInWhereOnlyBlanksAreSelectedAndOpensTheSettings(_ place: Place) {
        expectTheGear(in: place) { magicKey in
            let words = magicKey + Self.typed, end = place.range.location + (words as NSString).length
            return (place.before + words + place.after, NSRange(location: end, length: 0))
        }
    }

    @Test(arguments: words)
    func theGearOnlyOpensTheSettingsWhereAWordIsSelected(_ place: Place) {
        expectTheGear(in: place) { _ in (place.text, place.range) }
    }

    @Test(arguments: [HostProfile.chromium, .electron], Leaving.allCases)
    func whereTheAppMayTellItsSelectionLateAWordFoundAfterTheKeyStays(_ profile: HostProfile, _ leaving: Leaving) {
        for place in Self.blanks {
            let replayer = replay(place, leaving, on: profile) {
                ($0.selectionMayComeLate, $0.selectionAfterKey) = (true, Composer.Selection(text: "Bye"))
            }
            expectUntouched(replayer, place, leaving)
        }
    }

    @Test(arguments: [HostProfile.chromium, .electron], Leaving.allCases)
    func whereTheReadAfterTheKeyBringsNothingTheBlanksToldWithTheKeyCount(_ profile: HostProfile, _ leaving: Leaving) {
        for place in Self.blanks {
            expectWordsIn(replay(place, leaving, on: profile) { $0.selectionMayComeLate = true }, place, leaving)
        }
    }
}
