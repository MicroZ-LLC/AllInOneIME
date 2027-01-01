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

    private static let comparedAroundCaret = 20

    public func stillHolds(_ typed: String, at start: Int) -> Bool {
        let typed = Array(typed.utf16)
        guard !typed.isEmpty else { return false }
        let selected = client.selectedRange().location
        let caret = selected == NSNotFound ? typed.count : min(max(selected - start, 0), typed.count)
        return holds(typed, around: caret, at: start) == true && holds(typed, around: typed.count, at: start) != false
    }

    private func holds(_ typed: [UInt16], around caret: Int, at start: Int) -> Bool? {
        var (first, end) = (max(caret - Self.comparedAroundCaret, 0), min(caret + Self.comparedAroundCaret, typed.count))
        if UTF16.isTrailSurrogate(typed[first]) { first -= 1 }
        if end < typed.count, UTF16.isTrailSurrogate(typed[end]) { end += 1 }
        guard let there = read(NSRange(location: start + first, length: end - first)), there.utf16.count == end - first else { return nil }
        return there.utf16.elementsEqual(typed[first..<end])
    }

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
