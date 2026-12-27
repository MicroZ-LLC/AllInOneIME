import CoreGraphics
import Foundation

public struct MagicKeyBurst {
    public enum Effect: CaseIterable, Sendable {
        case stardust, wave, beam

        public static func next(after last: Effect?) -> Effect { allCases.filter { $0 != last }.randomElement() ?? .stardust }

        var length: Double {
            switch self {
            case .stardust: 2.3
            case .wave: 1.7
            case .beam: 1.9
            }
        }
    }

    public struct Key {
        public var cap: CGRect
        public var legend: CGPath
        var grains: [CGPoint]

        public init(cap: CGRect, legend: CGPath) {
            (self.cap, self.legend) = (cap, legend)
            grains = Self.grains(of: legend)
        }

        private static let grainGap: CGFloat = 0.75

        private static func grains(of legend: CGPath) -> [CGPoint] {
            let box = legend.boundingBoxOfPath
            guard !box.isNull, !box.isEmpty else { return [.zero] }
            let inked = stride(from: box.minY, through: box.maxY, by: grainGap).flatMap { y in
                stride(from: box.minX, through: box.maxX, by: grainGap).map { CGPoint(x: $0, y: y) }
            }.filter { legend.contains($0) }
            return inked.isEmpty ? [CGPoint(x: box.midX, y: box.midY)] : inked
        }
    }

    public struct Glimpse {
        public var opacity = 1.0
        public var heat = 0.0
        public var drop: CGFloat = 0
        public var scale: CGFloat = 1
    }

    struct Ring {
        var strength: Double
        var turn: Double
        var spread: CGFloat = 0
        var floor = 0.45
        var thickness: CGFloat = 1
    }

    struct Streak {
        var from: CGPoint
        var to: CGPoint
        var hue: Double
        var lavender: Double
        var whiteness: Double
        var opacity: Double
        var width: CGFloat
    }

    public let old: [Key]
    public let new: [Key]
    public let changed: Bool
    public let calm: Bool
    public let effect: Effect
    public let reach: CGFloat
    let keysLightFirst: Double
    let keysLandAfter: Double
    private let dust: [StarDust]
    let sparks: [LightSpark]

    static let keyStep = 0.17
    static let gather = 1.02
    private static let grainCount = 700
    private static let sparkCount = 150

    public init(from old: [Key], to new: [Key], changed: Bool, calm: Bool, effect: Effect = .stardust, reach: CGFloat = 350,
                seed: UInt64 = .random(in: .min ... .max)) {
        let staying = Self.staying(of: old, on: new)
        (self.old, self.new, self.changed, self.calm, self.effect) = (staying, new, changed, calm, effect)
        self.reach = max(reach, 0)
        let gathers = changed && effect == .stardust, still = calm || staying.isEmpty || new.isEmpty
        let later = Double(max(new.count - 1, 0)) * Self.keyStep
        keysLightFirst = calm || gathers || new.count < 2 ? 0 : later + 0.12
        keysLandAfter = calm || !gathers ? 0 : later
        var random = LightRandom(seed: seed)
        dust = still || effect != .stardust ? [] : (0..<Self.grainCount).map { _ in
            StarDust(from: staying, to: new, landingStep: changed ? Self.keyStep : 0, random: &random)
        }
        sparks = still || effect == .stardust ? [] : (0..<Self.sparkCount).map { _ in LightSpark(random: &random) }
    }

    public var duration: Double { calm ? 1 : effect.length + keysLightFirst + keysLandAfter }

    public var plate: CGRect { Self.plate(under: new) }

    var ringed: [CGRect] { MagicKeyLayout.platePadding > 0 ? [plate] : new.map(\.cap) }

    private static func plate(under keys: [Key]) -> CGRect {
        keys.map(\.cap).reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -MagicKeyLayout.platePadding, dy: -MagicKeyLayout.platePadding)
    }

    private static func staying(of old: [Key], on new: [Key]) -> [Key] {
        let plate = Self.plate(under: new)
        return old.filter { plate.contains(CGPoint(x: $0.cap.midX, y: $0.cap.midY)) }
    }

    public func oldLegend(_ index: Int, at time: Double) -> Glimpse {
        if calm { return Glimpse(opacity: changed ? 1 - Ease.inOut(time / 0.3) : 0) }
        if effect != .stardust { return leavingLegend(at: time) }
        let heat = keysLightFirst > 0 ? Ease.bump(time - Double(index) * Self.keyStep, 0, 0.1, 0.9) : Ease.bump(time, 0, 0.1, 0.7)
        return Glimpse(opacity: 1 - Ease.inOut((time - keysLightFirst - 0.08) / 0.2), heat: heat, drop: drop(index, at: time))
    }

    public func newLegend(_ index: Int, at time: Double) -> Glimpse {
        if calm { return Glimpse(opacity: changed ? Ease.inOut((time - 0.1) / 0.35) : 1, heat: 0.6 * Ease.bump(time, 0, 0.25, 0.9)) }
        if effect != .stardust { return litLegend(index, at: time) }
        let landing = time - keysLightFirst - landingDelay(index)
        return Glimpse(opacity: Ease.inOut((landing - Self.gather) / 0.24), heat: Ease.bump(landing, 1.05, 1.25, 1.9), drop: drop(index, at: time))
    }

    public func drop(_ index: Int, at time: Double) -> CGFloat {
        guard !calm else { return 0 }
        let together = time - keysLightFirst
        let press = keysLightFirst > 0 ? max(Ease.spring(time - Double(index) * Self.keyStep), 0.7 * Ease.spring(together)) : Ease.spring(together)
        guard effect == .stardust else { return CGFloat(2.4 * press) }
        return CGFloat(2.4 * press + 1.1 * Ease.bump(together - landingDelay(index), 1.12, 1.18, 1.42))
    }

    private func landingDelay(_ index: Int) -> Double { keysLandAfter > 0 ? Double(index) * Self.keyStep : 0 }

    func aura(at time: Double) -> Double { calm || effect != .stardust ? 0 : 0.34 * Ease.bump(time - keysLightFirst, 0.1, 0.5, 1.25) }

    func plateRings(at time: Double) -> [Ring] {
        if calm { return [Ring(strength: Ease.bump(time, 0, 0.3, 1), turn: 0.12)] }
        let together = time - keysLightFirst, landed = together - keysLandAfter
        if effect != .stardust { return [keyRing(at: together)] }
        let wave = (landed - 1.12) / 0.7
        let still = Ring(strength: 1.1 * Ease.bump(landed, 1.08, 1.24, 2.25), turn: 0.1 + together * 0.75)
        guard wave > 0, wave < 1 else { return [still] }
        return [still, Ring(strength: 0.4 * pow(1 - wave, 1.5), turn: together * 0.5, spread: CGFloat(40 * Ease.out(wave)))]
    }

    func capRing(_ index: Int, at time: Double) -> Ring {
        guard !calm, new.count > 1 else { return Ring(strength: 0, turn: 0) }
        let turn = 0.1 + Double(index) * 0.3 + time * 0.4
        guard keysLightFirst > 0 else {
            return Ring(strength: Ease.bump(time - 1.08 - Double(index) * Self.keyStep, 0, 0.1, 0.7), turn: turn, floor: 0.4, thickness: 0.7)
        }
        let others = Double(new.count - 1 - index) * Self.keyStep
        return Ring(strength: Ease.bump(time - Double(index) * Self.keyStep, 0, 0.1, 0.55 + others), turn: turn, floor: 0.4, thickness: 0.7)
    }

    func streaks(at time: Double) -> [Streak] {
        let together = time - keysLightFirst, plate = self.plate
        guard together > 0.06 else { return [] }
        switch effect {
        case .stardust: return dust.compactMap { $0.streak(at: together, around: plate) }
        case .wave: return sparks.compactMap { $0.thrown(at: together, around: plate) }
        case .beam: return sparks.compactMap { $0.drawnIn(at: together, to: plate) }
        }
    }
}

struct StarDust {
    private let start: CGPoint
    private let angle: Double
    private let end: CGPoint
    private let landing: Double
    private let delay: Double
    private let reach: Double
    private let weight: Double
    private let shade: Double
    private let flicker: Double
    private let escapes: Bool

    private static let blink = 0.022

    init(from old: [MagicKeyBurst.Key], to new: [MagicKeyBurst.Key], landingStep: Double, random: inout LightRandom) {
        func share() -> Double { Double.random(in: 0..<1, using: &random) }
        func pick<Element>(_ items: [Element]) -> (index: Int, item: Element) {
            let index = min(Int(share() * Double(items.count)), items.count - 1)
            return (index, items[index])
        }
        func place(_ grain: CGPoint, on key: MagicKeyBurst.Key) -> CGPoint { CGPoint(x: key.cap.midX + grain.x, y: key.cap.midY + grain.y) }
        let left = pick(old).item, leaving = pick(left.grains).item
        let (index, target) = pick(new)
        start = place(leaving, on: left)
        end = place(pick(target.grains).item, on: target)
        landing = Double(index) * landingStep
        let turn = share()
        reach = share()
        angle = atan2(Double(leaving.y), Double(leaving.x)) + turn * 1.6 + reach * 0.6
        flicker = turn
        delay = 0.14 * share()
        shade = share() * 0.14
        weight = share()
        escapes = share() < 0.13
    }

    func streak(at time: Double, around plate: CGRect) -> MagicKeyBurst.Streak? {
        let fade = escapes ? 1 - Ease.inOut((time - 0.9 - 3.5 * delay) / 0.8) : 1 - Ease.inOut((time - 1.14 - landing) / 0.24)
        guard fade > 0.01 else { return nil }
        let out = outward(at: time), wide = plate.width > plate.height * 1.3
        let twinkle = 0.6 + 0.4 * sin(time * 22 * (0.4 + weight) + flicker * 40)
        let steady = (wide ? 0.6 : 0.85) * (1 - out) + twinkle * out
        return MagicKeyBurst.Streak(
            from: position(at: time - Self.blink, around: plate), to: position(at: time, around: plate),
            hue: heading(at: time) / (2 * .pi) + time * 0.25 + shade, lavender: weight < 0.62 ? 0.8 : 0.1, whiteness: 0.06 + 0.4 * (1 - out),
            opacity: Ease.inOut((time - 0.06) / 0.12) * fade * steady,
            width: CGFloat(0.8 * (1 - out) + (0.7 + 1.5 * pow(weight, 3)) * out)
        )
    }

    private func leaving(at time: Double) -> Double { Ease.out((time - 0.08 - delay) / 0.42) }

    private func returning(at time: Double) -> Double { escapes ? 0 : Ease.inOut((time - 0.7 - delay - landing) / 0.46) }

    private func outward(at time: Double) -> Double { leaving(at: time) * (1 - returning(at: time)) }

    private func heading(at time: Double) -> Double { angle + 6.4 * Ease.out((time - 0.08) / 1.5) }

    private func position(at time: Double, around plate: CGRect) -> CGPoint {
        let drift = escapes ? 66 * weight * Ease.out((time - 0.7) / 1.5) : 0
        let orbit = Self.orbit(around: plate, heading: heading(at: time), gap: 11 + 23 * reach * reach + drift)
        return Self.between(Self.between(start, orbit, leaving(at: time)), end, returning(at: time))
    }

    private static func orbit(around plate: CGRect, heading: Double, gap: Double) -> CGPoint {
        let across = cos(heading), down = sin(heading), squared = pow(pow(across, 4) + pow(down, 4), -0.25)
        let radius = Double(plate.height) / 2 + gap, extra = max(0, Double(plate.width - plate.height) / 2)
        let sideways = across * squared, pastTheEnds = min(max(sideways * 1.15, -1), 1)
        return CGPoint(x: Double(plate.midX) + sideways * radius + pastTheEnds * extra, y: Double(plate.midY) + down * squared * radius)
    }

    private static func between(_ first: CGPoint, _ second: CGPoint, _ share: Double) -> CGPoint {
        CGPoint(x: first.x + (second.x - first.x) * share, y: first.y + (second.y - first.y) * share)
    }
}

enum Ease {
    private static func held(_ share: Double) -> Double { min(max(share, 0), 1) }

    static func out(_ share: Double) -> Double { 1 - pow(1 - held(share), 3) }

    static func inOut(_ share: Double) -> Double {
        let share = held(share)
        return share < 0.5 ? 4 * pow(share, 3) : 1 - pow(2 - 2 * share, 3) / 2
    }

    static func bump(_ time: Double, _ start: Double, _ peak: Double, _ end: Double) -> Double {
        held((time - start) / (peak - start)) * (1 - inOut((time - peak) / (end - peak)))
    }

    static func spring(_ time: Double) -> Double {
        guard time >= 0, time < 0.75 else { return 0 }
        return time < 0.08 ? time / 0.08 : exp(-(time - 0.08) * 8) * cos((time - 0.08) * 19)
    }
}
