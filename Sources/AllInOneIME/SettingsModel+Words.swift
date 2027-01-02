import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func showWords(_ list: [String]) {
        wordsField = list.joined(separator: ", ")
        wordsShown = list
        wordsEdited = false
    }

    func editWords(_ text: String) {
        guard text != wordsField else { return }
        wordsField = text
        wordsEdited = true
    }

    func commitWords() {
        guard !quitting, wordsEdited else { return }
        showWords(saveWords(field: wordsField, shown: wordsShown))
    }

    func flushWords() {
        guard wordsEdited else { return }
        saveWords(field: wordsField, shown: wordsShown)
        wordsShown = RedactionSettings.words(from: wordsField)
    }

    @discardableResult
    func addEnglishWords(_ text: String) -> EnglishWords.Added { store.addEnglishWords(text) }

    func removeEnglishWord(_ word: String) { store.removeEnglishWord(word) }

    func restoreCandidate(_ text: String) { store.restoreCandidate(text) }
}
