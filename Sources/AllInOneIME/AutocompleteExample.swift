import AllInOneIMECore
import AllInOneIMEMac
import Foundation

struct AutocompleteExampleText: Equatable {
    var typed: String
    var suggestion: String

    static var current: AutocompleteExampleText {
        AutocompleteExampleText(typed: tr("这周五晚上我们", "Can we push the deadline"), suggestion: tr("去吃火锅吧？", " to Monday?"))
    }

    var timeline: AutocompleteExampleTimeline { AutocompleteExampleTimeline(letters: typed.count) }
}
