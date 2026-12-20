import AllInOneIMECore
import AllInOneIMEMac
import Foundation

@MainActor
enum LearnedShared {
    static var store = LearnedStore(file: LearnedStore.defaultURL, autocomplete: AutocompleteSwitch.store, temperature: .shared)

    static func moveInWhatWasLearnedBefore() {
        switch LegacyLearned.move(into: store) {
        case .nothingToMove:
            break
        case let .moved(typosOff, picks):
            log.notice("learned: moved in what was kept before (\(typosOff) apps without typos, \(picks) rows picked)")
        case .failed:
            log.error("learned: the store couldn't be written; what was kept before stays where it is")
        }
    }
}
