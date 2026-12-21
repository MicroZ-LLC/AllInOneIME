import AllInOneIMECore

public struct MagicCharacterRecorder: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case recording
        case recorded(String)
        case refused(String, Config.CommandTriggerProblem)
        case cancelled
    }

    public private(set) var state: State = .idle

    private static let escape: UInt16 = 0x35

    public init() {}

    public mutating func start() {
        state = .recording
    }

    public mutating func cancel() {
        guard state == .recording else { return }
        state = .cancelled
    }

    @discardableResult
    public mutating func keyDown(keyCode: UInt16, characters: String, modifiers: Modifiers, isRepeat: Bool) -> Bool {
        guard state == .recording else { return false }
        if isRepeat || !modifiers.intersection([.command, .control]).isEmpty { return true }
        if keyCode == Self.escape {
            state = .cancelled
        } else if let problem = Config.offeredCommandTriggerProblem(characters) {
            state = .refused(characters, problem)
        } else {
            state = .recorded(characters)
        }
        return true
    }
}
