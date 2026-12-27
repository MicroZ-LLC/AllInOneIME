import CoreGraphics
import Foundation

extension MagicKeyBurst {
    public struct Moment {
        public var drops: [CGFloat]
        public var sweeps: [Sweep]
    }

    public struct Sweep {
        public struct Stop {
            public var offset: CGFloat
            public var strength: Double
        }

        public var front: CGFloat
        public var stops: [Stop]

        func dimmed(to strength: Double) -> Sweep {
            Sweep(front: front, stops: stops.map { Stop(offset: $0.offset, strength: $0.strength * strength) })
        }
    }

    struct Beam {
        var run: Double
        var strength: Double
    }

    private static let beamLeaves = 0.2
    private static let waves: [(delay: Double, strength: Double)] = [(0, 1), (0.13, 0.6), (0.29, 0.35)]

    func leavingLegend(at time: Double) -> Glimpse {
        Glimpse(opacity: changed ? 1 - Ease.inOut((time - 0.04) / 0.2) : 0, scale: CGFloat(1 + 0.5 * Ease.inOut(time / 0.24)))
    }

    func litLegend(_ index: Int, at time: Double) -> Glimpse {
        let own = time - (keysLightFirst > 0 ? Double(index) * Self.keyStep : 0)
        let heat = max(Ease.bump(own, 0, 0.1, 0.8), Ease.bump(time - keysLightFirst, 0, 0.1, 0.7))
        guard changed else { return Glimpse(heat: heat, drop: drop(index, at: time)) }
        return Glimpse(opacity: Ease.inOut((own - 0.1) / 0.2), heat: heat, drop: drop(index, at: time), scale: CGFloat(0.5 + 0.5 * Ease.out((own - 0.1) / 0.3)))
    }

    func keyRing(at time: Double) -> Ring {
        effect == .wave ? Ring(strength: 1.2 * Ease.bump(time, 0, 0.1, 1.5), turn: 0.1 + time * 0.6, floor: 0.5)
                        : Ring(strength: 1.2 * Ease.bump(time, 0, 0.22, 1.5), turn: 0.5, floor: 0.25)
    }

    func rowWaves(at time: Double) -> [Ring] {
        guard effect == .wave, !calm else { return [] }
        let together = time - keysLightFirst
        return Self.waves.enumerated().compactMap { index, wave in
            let way = (together - 0.06 - wave.delay) / 1.15
            guard way > 0, way < 1 else { return nil }
            return Ring(strength: wave.strength * 1.5 * pow(1 - way, 1.35), turn: 0.12 + together * 0.35 + Double(index) * 0.3,
                        spread: spread(way), floor: 0.55, thickness: CGFloat(1 + way * 1.5))
        }
    }

    private func spread(_ way: Double) -> CGFloat { (reach + 40) * CGFloat(pow(Ease.out(way * 0.8), 1.1)) }

    func beam(at time: Double) -> Beam? {
        guard effect == .beam, !calm else { return nil }
        let together = time - keysLightFirst - Self.beamLeaves
        let strength = (1 - Ease.inOut(together - 0.55)) * min(max(together / 0.06, 0), 1)
        return strength > 0.004 ? Beam(run: Ease.out(together / 0.75), strength: strength) : nil
    }

    func beamSparks(at time: Double, from start: CGPoint) -> [Streak] {
        guard effect == .beam, !calm else { return [] }
        let together = time - keysLightFirst
        return sparks.compactMap { $0.shot(at: together, from: start, length: beamLength) }
    }

    var beamLength: CGFloat { reach + 73 }

    func sweep(at time: Double) -> Sweep? {
        guard !calm, effect != .stardust else { return nil }
        let together = time - keysLightFirst, plate = self.plate
        if effect == .wave {
            let way = (together - 0.06) / 1.15, strength = 1 - min(max(together / 1.6, 0), 1)
            guard way > 0, together < 1.3 else { return nil }
            return Sweep(front: plate.maxX + spread(way), stops: Self.stops([(-52, 0), (-26, 0.37), (0, 1), (26, 0.37), (52, 0)], strength))
        }
        let strength = 1 - Ease.inOut((together - 0.8) / 0.7)
        guard together > Self.beamLeaves, strength > 0.004 else { return nil }
        let front = plate.maxX + CGFloat(Ease.out((together - Self.beamLeaves) / 0.75)) * beamLength
        return Sweep(front: front, stops: Self.stops([(-300, 0), (-158, 0.14), (-88, 0.37), (-18, 1), (0, 0)], strength))
    }

    private static func stops(_ shape: [(CGFloat, Double)], _ strength: Double) -> [Sweep.Stop] {
        shape.map { Sweep.Stop(offset: $0.0, strength: $0.1 * strength) }
    }
}

struct LightSpark {
    private let place: Double
    private let turn: Double
    private let reach: Double
    private let weight: Double

    init(random: inout LightRandom) {
        func share() -> Double { Double.random(in: 0..<1, using: &random) }
        (place, turn, reach, weight) = (share(), share(), share(), share())
    }

    func thrown(at time: Double, around plate: CGRect) -> MagicKeyBurst.Streak? {
        let life = 0.5 + 0.7 * weight, fade = min(max((time - 0.07) / 0.05, 0), 1) * (1 - Ease.inOut((time - 0.2) / life))
        guard fade > 0.01 else { return nil }
        func point(_ time: Double) -> CGPoint {
            let way = Ease.out((time - 0.07 - 0.05 * place) / (0.7 + 0.7 * weight))
            return Self.around(plate, turn: turn, radius: 34 + (26 + 80 * reach) * way, flat: 0.8)
        }
        return MagicKeyBurst.Streak(from: point(time - 0.03), to: point(time), hue: turn + place * 0.1, lavender: 0, whiteness: 0,
                                    opacity: fade, width: CGFloat(0.8 + 1.2 * weight))
    }

    private var isDrawnIn: Bool { place < 0.3 }

    func drawnIn(at time: Double, to plate: CGRect) -> MagicKeyBurst.Streak? {
        let fade = Ease.bump(time, 0.02, 0.16, 0.27)
        guard isDrawnIn, fade > 0.01 else { return nil }
        func point(_ time: Double) -> CGPoint {
            let way = min(max(time / 0.24, 0), 1), far = 62 + 20 * reach
            return Self.around(plate, turn: turn, radius: far + (20 - far) * way * way, flat: 0.75)
        }
        return pale(from: point(time - 0.025), to: point(time), opacity: fade)
    }

    func shot(at time: Double, from start: CGPoint, length: CGFloat) -> MagicKeyBurst.Streak? {
        let since = time - 0.2 - 0.22 * weight
        let fade = min(max(since / 0.08, 0), 1) * (1 - Ease.inOut((since - 0.35) / 0.9)) * (0.6 + 0.4 * sin(time * 18 + turn * 50))
        guard !isDrawnIn, fade > 0.01 else { return nil }
        func point(_ time: Double) -> CGPoint {
            let way = Ease.out((time - 0.2 - 0.22 * weight) / (0.8 + 0.7 * reach))
            return CGPoint(x: Double(start.x) + way * Double(length) * (0.25 + 0.75 * turn),
                           y: Double(start.y) + (reach - 0.5) * 2 * (16 + 34 * way) + 3 * sin(time * 5 + place * 30))
        }
        return pale(from: point(time - 0.02), to: point(time), opacity: fade)
    }

    private func pale(from: CGPoint, to: CGPoint, opacity: Double) -> MagicKeyBurst.Streak {
        MagicKeyBurst.Streak(from: from, to: to, hue: 0, lavender: 1, whiteness: 0.75, opacity: opacity, width: CGFloat(0.7 + 1.3 * weight * weight))
    }

    private static func around(_ plate: CGRect, turn: Double, radius: Double, flat: Double) -> CGPoint {
        let angle = turn * 2 * .pi, extra = max(0, Double(plate.width - plate.height) / 2)
        return CGPoint(x: Double(plate.midX) + cos(angle) * (radius + extra), y: Double(plate.midY) + sin(angle) * radius * flat)
    }
}
