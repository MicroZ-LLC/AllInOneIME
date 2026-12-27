import AllInOneIMECore

public struct MagicKeyRecorder: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case recording
        case character(String)
        case refused(String, Config.CommandTriggerProblem)
        case chord(KeyShortcut)
        case unseen(KeyShortcut?)
        case cancelled
    }

    public private(set) var state: State = .idle
    private var chord: MagicChordRecorder

    public init(hearsBelow: Bool) {
        chord = MagicChordRecorder(hearsBelow: hearsBelow)
    }

    public mutating func start() {
        chord.start()
        state = .recording
    }

    public mutating func flagsChanged(_ modifiers: Modifiers) {
        guard state == .recording else { return }
        chord.flagsChanged(Self.isShiftAlone(modifiers) ? [] : modifiers)
        follow()
    }

    @discardableResult
    public mutating func keyDown(keyCode: UInt16, usage: UInt16, modifiers: Modifiers, typed: String, characters: String, isRepeat: Bool)
        -> Bool
    {
        guard state == .recording else { return false }
        if isRepeat { return true }
        if modifiers.intersection([.command, .control]).isEmpty {
            if Config.commandTriggers.contains(typed) {
                state = .character(typed)
                return true
            }
            if !modifiers.contains(.option), Self.isText(typed), let problem = Config.offeredCommandTriggerProblem(typed) {
                state = .refused(typed, problem)
                return true
            }
        }
        chord.keyDown(keyCode: keyCode, usage: usage, modifiers: modifiers, characters: characters, isRepeat: false)
        follow()
        return true
    }

    public mutating func heardBelow(keyCode: UInt16, usage: UInt16, modifiers: Modifiers, characters: String) {
        guard state == .recording, !Self.isShiftAlone(modifiers) else { return }
        chord.heardBelow(keyCode: keyCode, usage: usage, modifiers: modifiers, characters: characters)
    }

    private mutating func follow() {
        switch chord.state {
        case .idle, .recording: break
        case let .recorded(shortcut): state = .chord(shortcut)
        case let .unseen(shortcut): state = .unseen(shortcut)
        case .cancelled: state = .cancelled
        }
    }

    private static func isShiftAlone(_ modifiers: Modifiers) -> Bool {
        modifiers.contains(.shift) && modifiers.isDisjoint(with: [.command, .control, .option, .function])
    }

    private static func isText(_ typed: String) -> Bool {
        !typed.isEmpty
            && typed.unicodeScalars.allSatisfy { scalar in
                !scalar.properties.isWhitespace && scalar.value > 0x20 && scalar.value != 0x7F && !(0xF700...0xF8FF).contains(scalar.value)
            }
    }
}
