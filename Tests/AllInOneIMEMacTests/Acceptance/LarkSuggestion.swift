import Foundation

enum LarkSuggestion {
    static let suggestion = "ld, how are you?"
    static let reminder = "Remind me tomorrow at 15:00"

    struct Host: Codable {
        var app: String
        var bundle: String
        var locked: String?
    }

    struct Press: Codable {
        var code: UInt16
        var characters: String
        var flags: UInt = 0
    }

    struct Request: Codable {
        var hosts: [Host]
        var typed = ""
        var rounds: [[Press]] = []
        var atTheKeyTap = false
    }

    struct Shown: Codable, CustomStringConvertible {
        var afterTheText: String?
        var atTheCaret = false
        var wasAfterTheText = false
        var panelShows = false
        var panel: [String] = []
        var footer = ""
        var panelCoversTheLine = false

        var nothing: Bool { afterTheText == nil && !panelShows }

        var description: String {
            let text = afterTheText.map { "\"\($0)\" after the text\(atTheCaret ? "" : ", not at the caret")" }
            let rows = panelShows ? "the panel with \(panel), \"\(footer)\"\(panelCoversTheLine ? ", over the line of the text" : "")" : nil
            let now = [text, rows].compactMap { $0 }.joined(separator: " and ")
            return (now.isEmpty ? "nothing" : now) + (wasAfterTheText && text == nil ? " (it was after the text before)" : "")
        }
    }

    struct Placed: Codable {
        var app: String
        var known: String
        var suggestion: Shown
        var reminder: Shown
    }

    struct Step: Codable {
        var taken: Bool
        var text: String
        var sent: [String]
        var reminders: Int
        var atOnce: Shown
        var later: Shown
    }

    struct Round: Codable {
        var start: Shown
        var steps: [Step]
    }

    struct Report: Codable {
        var placed: [Placed] = []
        var rounds: [Round] = []
    }
}
