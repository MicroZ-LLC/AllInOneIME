import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension CommandEditor {
    static let placeholders = ["{input}", "{name?}", "{clipboard}", "{selection}", "{date}", "{time}", "{date:EEEE}", "{cursor}"]

    static func preview(_ text: String, now: Date = Date()) -> String {
        let template = SnippetTemplate.parse(text)
        let values = SnippetValues(input: "‹input›", fields: template.fieldLabels.map { "‹\($0)›" }, clipboard: "‹clipboard›",
                                   selection: "‹selection›", now: now, timeZone: .current, locale: Locale(identifier: UIText.language))
        let rendered = template.render(values)
        guard let back = rendered.caretBack else { return rendered.text }
        let units = Array(rendered.text.utf16)
        let at = max(units.count - back, 0)
        return String(decoding: units[..<at], as: UTF16.self) + "▏" + String(decoding: units[at...], as: UTF16.self)
    }

    static func describe(_ problem: CustomCommand.Problem) -> String { UIText.describe(problem) }
}
