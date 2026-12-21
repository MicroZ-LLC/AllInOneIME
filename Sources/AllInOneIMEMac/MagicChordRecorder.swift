import AllInOneIMECore

public struct MagicChordRecorder: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case recording
        case recorded(KeyShortcut)
        case unseen(KeyShortcut?)
        case cancelled
    }

    public private(set) var state: State = .idle
    private let hearsBelow: Bool
    private var modifierDown = false
    private var heard: KeyShortcut?

    private static let kinds: Modifiers = [.shift, .control, .option, .command]
    private static let escape: UInt16 = 0x35

    public init(hearsBelow: Bool) {
        self.hearsBelow = hearsBelow
    }

    public mutating func start() {
        state = .recording
        modifierDown = false
        heard = nil
    }

    public mutating func cancel() {
        guard state == .recording else { return }
        state = .cancelled
    }

    public mutating func flagsChanged(_ modifiers: Modifiers) {
        guard state == .recording else { return }
        if !modifiers.intersection(Self.kinds).isEmpty {
            modifierDown = true
            return
        }
        guard modifierDown else { return }
        modifierDown = false
        if !hearsBelow {
            state = .unseen(nil)
        } else if let heard {
            state = .unseen(heard)
        }
        heard = nil
    }

    @discardableResult
    public mutating func keyDown(keyCode: UInt16, usage: UInt16, modifiers: Modifiers, characters: String, isRepeat: Bool) -> Bool {
        guard state == .recording else { return false }
        if isRepeat { return true }
        if keyCode == Self.escape, modifiers.intersection([.control, .option, .command]).isEmpty {
            state = .cancelled
        } else {
            state = .recorded(MagicChord.recorded(keyCode: keyCode, usage: usage, modifiers: modifiers, characters: characters))
        }
        return true
    }

    public mutating func heardBelow(keyCode: UInt16, usage: UInt16, modifiers: Modifiers, characters: String) {
        guard state == .recording, hearsBelow, !modifiers.intersection(Self.kinds).isEmpty else { return }
        heard = MagicChord.recorded(keyCode: keyCode, usage: usage, modifiers: modifiers, characters: characters)
    }
}
