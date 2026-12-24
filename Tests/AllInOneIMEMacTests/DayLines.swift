import Foundation

enum DayLines {
    static func without(_ lines: [String]) -> [String] {
        lines.filter { $0.range(of: #"^(Sun|Mon|Tue|Wed|Thu|Fri|Sat) \d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil }
    }
}
