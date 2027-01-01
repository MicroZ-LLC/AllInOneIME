import AllInOneIMECore
import AppKit
import InputMethodKit

public final class TypingField: TypeOut.Field {
    public let client: IMKTextInput
    public let pastesControls: Bool
    public var toPaste: [String] = []
    public var firstRange: NSRange?
    public var clicked = false

    public init(_ client: IMKTextInput, pastesControls: Bool) {
        self.client = client
        self.pastesControls = pastesControls
    }

    public var caret: Int? {
        if let firstRange { return firstRange.location }
        let range = client.selectedRange()
        return range.location != NSNotFound && range.length == 0 ? range.location : nil
    }

    public var length: Int? {
        let length = client.length()
        return length >= 0 && length != NSNotFound ? length : nil
    }

    public func read(_ range: NSRange) -> String? { client.attributedSubstring(from: range)?.string }

    public func type(_ text: String) {
        if pastesControls, let character = text.first, text.count == 1, Composer.actsInTerminal(text) {
            toPaste.append(character.isNewline ? "\n" : text)
        } else {
            client.insertText(text, replacementRange: firstRange ?? NSRange(location: NSNotFound, length: NSNotFound))
            firstRange = nil
        }
    }

    public func replace(_ range: NSRange, with text: String) { client.insertText(text, replacementRange: range) }
}
