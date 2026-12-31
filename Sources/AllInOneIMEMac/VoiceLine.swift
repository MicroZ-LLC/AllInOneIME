import Foundation

public struct VoiceLook: Equatable, Sendable {
    public enum Stage: Sendable {
        case idle, hearing, settling, placed, kept
    }

    public var stage: Stage
    public var text: String

    public init(stage: Stage = .idle, text: String = "") { (self.stage, self.text) = (stage, text) }
}

struct VoiceLine: Equatable, Sendable {
    static let height = 40.0
    static let restingWidth = 58.0
    static let widest = 400.0
    static let inset = 16.0
    static let tail = 30.0
    static let hearingTail = 70.0
    static let placedShows = 0.8

    private(set) var width = Self.restingWidth
    private(set) var caret = 0.0
    private(set) var strength = 0.9
    private(set) var length = 0.3
    private(set) var loudness = 0.0
    private var tail = Self.tail
    private(set) var isSettled = false

    static func showsText(_ look: VoiceLook, age: Double) -> Bool {
        switch look.stage {
        case .idle: false
        case .placed: age < placedShows
        case .hearing, .settling, .kept: true
        }
    }

    mutating func advance(_ look: VoiceLook, textWidth: Double, heard: Double?, age: Double, by elapsed: Double, jumps: Bool) {
        let isHearing = look.stage == .hearing, voice = isHearing ? min(max(heard ?? 0, 0), 1) : 0
        loudness = jumps ? (isHearing ? 0.6 : 0) : Self.eased(loudness, to: voice, over: voice > loudness ? 0.045 : 0.14, elapsed)
        let shows = Self.showsText(look, age: age), light = light(for: look.stage)
        let goal = (width: shows ? openWidth(textWidth, light: light.room, atLeast: look.stage == .hearing ? 150 : 110) : Self.restingWidth, caret: shows ? textWidth : 0)
        width = Self.near(jumps ? goal.width : Self.eased(width, to: goal.width, over: 0.1, elapsed), goal.width)
        caret = Self.near(jumps ? goal.caret : Self.eased(caret, to: goal.caret, over: 0.06, elapsed), goal.caret)
        let room = isHearing ? Self.hearingTail : Self.tail
        tail = Self.near(jumps ? room : Self.eased(tail, to: room, over: 0.06, elapsed), room)
        strength = Self.near(jumps ? light.strength : Self.eased(strength, to: light.strength, over: 0.08, elapsed), light.strength, within: 0.01)
        length = Self.near(jumps ? light.length : Self.eased(length, to: light.length, over: 0.07, elapsed), light.length, within: 0.01)
        isSettled = width == goal.width && caret == goal.caret && tail == room && strength == light.strength && length == light.length
            && (jumps || !isHearing) && (look.stage != .placed || age >= Self.placedShows)
    }

    var caretX: Double { min(Self.inset + 2 + caret, width - tail) }

    var textX: Double { caretX - caret - 2 }

    private struct Light {
        var strength: Double
        var length: Double
        var room: Double
    }

    private func light(for stage: VoiceLook.Stage) -> Light {
        switch stage {
        case .idle: Light(strength: 0.9, length: 0.3, room: 24)
        case .hearing: Light(strength: min(0.85 + 0.3 * loudness, 1), length: 0.5 + 0.95 * loudness, room: 104)
        case .settling: Light(strength: 0.95, length: 0.5, room: 34)
        case .placed, .kept: Light(strength: 0.3, length: 0.5, room: Self.tail)
        }
    }

    private func openWidth(_ text: Double, light room: Double, atLeast least: Double) -> Double {
        min(max(Self.inset + 2 + text + room, least), Self.widest).rounded(.up)
    }

    private static func eased(_ value: Double, to goal: Double, over time: Double, _ elapsed: Double) -> Double {
        value + (goal - value) * (1 - exp(-max(elapsed, 0) / time))
    }

    private static func near(_ value: Double, _ goal: Double, within: Double = 0.4) -> Double { abs(value - goal) < within ? goal : value }
}
