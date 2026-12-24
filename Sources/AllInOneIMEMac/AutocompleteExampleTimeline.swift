import Foundation

public struct AutocompleteExampleMoment: Equatable, Sendable {
    public var typedLetters: Int
    public var caretShown: Bool
    public var suggestionOpacity: Double
    public var keyPressed: Bool
    public var taken: Bool

    public init(typedLetters: Int, caretShown: Bool = true, suggestionOpacity: Double = 0, keyPressed: Bool = false, taken: Bool = false) {
        self.typedLetters = typedLetters
        self.caretShown = caretShown
        self.suggestionOpacity = suggestionOpacity
        self.keyPressed = keyPressed
        self.taken = taken
    }

    public var suggestionShown: Bool { suggestionOpacity > 0 }
}

public struct AutocompleteExampleTimeline: Equatable, Sendable {
    public static let beforeTyping: TimeInterval = 0.5
    public static let pause: TimeInterval = 0.6
    public static let fadeIn: TimeInterval = 0.2
    public static let reading: TimeInterval = 1.1
    public static let keyPress: TimeInterval = 0.35
    public static let rest: TimeInterval = 1.5
    public static let blink: TimeInterval = 0.5

    public let letters: Int
    public let letterTime: TimeInterval

    public init(letters: Int) {
        self.letters = max(letters, 1)
        letterTime = min(max(1.5 / Double(self.letters), 0.05), 0.17)
    }

    public var typingEnds: TimeInterval { Self.beforeTyping + letterTime * Double(letters - 1) }
    public var suggestionStarts: TimeInterval { typingEnds + Self.pause }
    public var pressStarts: TimeInterval { suggestionStarts + Self.fadeIn + Self.reading }
    public var taken: TimeInterval { pressStarts + Self.keyPress }
    public var length: TimeInterval { taken + Self.rest }

    public var still: AutocompleteExampleMoment { AutocompleteExampleMoment(typedLetters: letters, suggestionOpacity: 1) }

    public func moment(at elapsed: TimeInterval) -> AutocompleteExampleMoment {
        let time = max(elapsed, 0).truncatingRemainder(dividingBy: length)
        if time < Self.beforeTyping { return AutocompleteExampleMoment(typedLetters: 0, caretShown: Self.caretShown(time)) }
        if time < typingEnds { return AutocompleteExampleMoment(typedLetters: 1 + Int((time - Self.beforeTyping) / letterTime)) }
        if time >= taken {
            return AutocompleteExampleMoment(typedLetters: letters, caretShown: Self.caretShown(time - taken), taken: true)
        }
        let reading = suggestionStarts..<pressStarts
        return AutocompleteExampleMoment(typedLetters: letters, caretShown: !reading.contains(time) || Self.caretShown(time - suggestionStarts),
                                         suggestionOpacity: min(max((time - suggestionStarts) / Self.fadeIn, 0), 1), keyPressed: time >= pressStarts)
    }

    private static func caretShown(_ idle: TimeInterval) -> Bool { Int(idle / blink).isMultiple(of: 2) }
}
