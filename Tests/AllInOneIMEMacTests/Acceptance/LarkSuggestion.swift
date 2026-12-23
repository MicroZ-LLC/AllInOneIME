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

    enum Pointer: String, Codable, CaseIterable {
        case wheel = "the wheel", left = "the left button", right = "the right button", other = "another button"
    }

    enum Second: String, Codable { case french, zhuyin, korean, code }

    enum Act: Codable {
        case press(Press)
        case tapShift
        case notice(String, seconds: TimeInterval)
        case untilTheNoticeIsOver
        case wait(TimeInterval)
        case pointer(Pointer, onThePanel: Bool)
        case turnAutocompleteOff(noticeFor: TimeInterval)
        case leaveTheField
        case goToAnotherApp
    }

    struct Round: Codable {
        var first: [Act] = []
        var typed: String
        var acts: [Act]
        var atTheKeyTap = false
        var lookedAtAfterAKey: TimeInterval = 1
        var second = Second.french
    }

    struct Request: Codable {
        var hosts: [Host]
        var rounds: [Round] = []
        var watchesThePointer = false
    }

    struct Shown: Codable, CustomStringConvertible {
        var afterTheText: String?
        var atTheCaret = false
        var wasAfterTheText = false
        var panelShows = false
        var panel: [String] = []
        var footer = ""
        var notice: String?
        var composed: String?
        var panelCoversTheLine = false
        var watchedOnThePanel = 0
        var watchedElsewhere = 0

        var nothing: Bool { afterTheText == nil && !panelShows }

        var description: String {
            let text = afterTheText.map { "\"\($0)\" after the text\(atTheCaret ? "" : ", not at the caret")" }
            let (said, typed) = (notice.map { "the notice \"\($0)\"" }, composed.map { "what is composed, \"\($0)\"" })
            let rows = "the panel with \(panel), \"\(footer)\"\(panelCoversTheLine ? ", over the line of the text" : "")"
            let shown = panelShows && (!panel.isEmpty || said == nil && typed == nil) ? rows : nil
            let now = [text, shown, said, typed].compactMap { $0 }.joined(separator: " and ")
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
        var lines: [String]
        var atOnce: Shown
        var later: Shown
    }

    struct Played: Codable {
        var start: Shown
        var steps: [Step]
    }

    struct Report: Codable {
        var placed: [Placed] = []
        var rounds: [Played] = []
    }
}
