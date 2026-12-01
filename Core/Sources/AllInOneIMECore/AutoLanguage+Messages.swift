import Foundation

/// The conversation's last messages as the shell read them (`ConversationRead.messages`: the pieces of text above the
/// field, one per line) hold the app's interface too: a time or a date over the messages ("下午 2:23", "10:02 AM",
/// "Yesterday") and the sender's name before each one. In a Chinese interface each time brings "上午"/"下午", enough to
/// outvote short English messages, and English names can outvote short Chinese ones; what is left is the messages.
extension AutoLanguage {
    /// A line this long at most that comes twice or more is taken for a name (a sender's, over each message).
    static let repeatedLine = 24

    /// `messages` without the lines that are only a time or a date (`isTimeOrDate`), nor the short lines that come twice
    /// or more (`repeatedLine`: the senders' names), in their order, one per line.
    static func messageText(_ messages: String) -> String {
        let lines = messages.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !isTimeOrDate($0) }
        var seen: [String: Int] = [:]
        for line in lines where line.count <= repeatedLine { seen[line, default: 0] += 1 }
        return lines.filter { (seen[$0] ?? 0) < 2 }.joined(separator: "\n")
    }

    /// Words a time or a date is written with, in small letters, the dots of "a.m." left out.
    static let timeWords: Set<String> = [
        "am", "pm", "at", "today", "yesterday",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "mon", "tue", "tues", "wed", "thu", "thur", "thurs", "fri", "sat", "sun",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november",
        "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// The Han characters a time or a date is written with: 上午/下午/晚上, 今天/昨天/前天, 星期一/周日/礼拜天, 年 月 日 号, 时 分 秒
    /// 点, and the numbers.
    static let timeCharacters = Set("上下中午晚凌晨早傍今昨前天星期周礼拜日年月号时分秒点一二三四五六七八九十〇零")

    /// Whether `line` is only a time or a date: digits, marks between them, `timeWords` and `timeCharacters`, nothing else.
    static func isTimeOrDate(_ line: String) -> Bool {
        var word = "", any = false
        for character in line.lowercased() + " " {
            if character.isASCII && character.isLetter || character == "." && !word.isEmpty {
                word.append(character)
                continue
            }
            if !word.isEmpty {
                guard timeWords.contains(word.replacingOccurrences(of: ".", with: "")) else { return false }
                (word, any) = ("", true)
            }
            if character.isNumber || timeCharacters.contains(character) {
                any = true
            } else if !(character.isWhitespace || ":/-.,，、·".contains(character)) {
                return false
            }
        }
        return any
    }
}
