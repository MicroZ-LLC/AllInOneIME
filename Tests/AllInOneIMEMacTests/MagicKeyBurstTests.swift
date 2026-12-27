import AppKit
import Testing
@testable import AllInOneIMEMac

struct MagicKeyBurstTests {
    static let side = MagicKeyLayout.cardKeyHeight
    static let edge = MagicKeyLayout.platePadding

    static func key(_ left: CGFloat, width: CGFloat = side) -> MagicKeyBurst.Key {
        MagicKeyBurst.Key(cap: CGRect(x: left, y: edge, width: width, height: side),
                          legend: CGPath(ellipseIn: CGRect(x: -10, y: -6, width: 20, height: 12), transform: nil))
    }

    static var single: [MagicKeyBurst.Key] { [key(edge)] }
    static var chord: [MagicKeyBurst.Key] { [key(edge), key(edge + side + 8, width: side * 3)] }

    static func burst(from old: [MagicKeyBurst.Key] = single, to new: [MagicKeyBurst.Key] = single, changed: Bool = false, calm: Bool = false,
                      effect: MagicKeyBurst.Effect = .stardust) -> MagicKeyBurst {
        MagicKeyBurst(from: old, to: new, changed: changed, calm: calm, effect: effect, seed: 7)
    }

    static func every() -> [MagicKeyBurst] {
        MagicKeyBurst.Effect.allCases.flatMap { effect in
            [burst(effect: effect), burst(changed: true, effect: effect), burst(from: chord, to: chord, effect: effect),
             burst(to: chord, changed: true, effect: effect), burst(from: chord, changed: true, effect: effect)]
        } + [burst(calm: true), burst(to: chord, changed: true, calm: true)]
    }

    @Test func itStartsOnTheOldLegendAndEndsAtRestOnTheNewOne() {
        for burst in Self.every() where burst.changed || (!burst.calm && burst.effect == .stardust) {
            #expect(burst.oldLegend(0, at: 0).opacity > 0.99 && burst.newLegend(0, at: 0).opacity < 0.01)
            #expect(burst.streaks(at: 0).isEmpty && burst.streaks(at: burst.duration).isEmpty)
            for index in burst.new.indices {
                let end = burst.newLegend(index, at: burst.duration)
                #expect(end.opacity > 0.99 && end.heat < 0.01 && abs(end.drop) < 0.05)
                #expect(burst.capRing(index, at: burst.duration).strength < 0.01)
            }
            #expect(burst.plateRings(at: burst.duration).allSatisfy { $0.strength < 0.01 })
        }
    }

    @Test func aClickedCombinationLightsItsKeysOneByOneAndThenScatters() {
        let burst = Self.burst(from: Self.chord, to: Self.chord)
        #expect(burst.capRing(0, at: 0.1).strength > 0.9 && burst.capRing(1, at: 0.1).strength < 0.01)
        #expect(burst.capRing(1, at: 0.27).strength > 0.9)
        #expect(burst.streaks(at: 0.27).isEmpty && !burst.streaks(at: 0.8).isEmpty)
    }

    @Test func aNewCombinationLandsKeyByKey() {
        let burst = Self.burst(to: Self.chord, changed: true)
        #expect(!burst.streaks(at: 0.3).isEmpty)
        let first = burst.newLegend(0, at: 1.2).opacity, second = burst.newLegend(1, at: 1.2).opacity
        #expect(first > 0.8 && second < 0.1)
    }

    @Test func theDustCirclesThePlateAndGathersOnTheNewKeys() {
        let burst = Self.burst(to: Self.chord, changed: true)
        let circling = burst.streaks(at: 0.68).filter { !burst.plate.contains($0.to) }
        #expect(circling.count > 350)
        let gathered = burst.streaks(at: 1.33).filter { streak in burst.new.contains { $0.cap.contains(streak.to) } }
        #expect(gathered.count > 200)
    }

    @Test func theDustGoesAroundTheKeysAndNotOverThem() {
        for keys in [Self.single, Self.chord] {
            let burst = Self.burst(from: keys, to: keys)
            let circling = burst.streaks(at: burst.keysLightFirst + 0.67)
            #expect(circling.count > 350 && !circling.contains { streak in burst.plate.contains(streak.to) })
        }
    }

    @Test(arguments: MagicKeyBurst.Effect.allCases) func aKeyThatGoesAwayTakesItsSymbolAndItsDustAlong(effect: MagicKeyBurst.Effect) {
        let burst = Self.burst(from: Self.chord, changed: true, effect: effect)
        #expect(burst.old.count == 1)
        guard effect == .stardust else { return }
        let leaving = burst.streaks(at: 0.1)
        #expect(!leaving.isEmpty && leaving.allSatisfy { $0.from.x < burst.plate.maxX })
    }

    @Test func reducedMotionOnlyGlows() {
        let burst = Self.burst(to: Self.chord, changed: true, calm: true)
        for time in stride(from: 0, through: burst.duration, by: 0.05) {
            #expect(burst.streaks(at: time).isEmpty && burst.drop(0, at: time) == 0 && burst.aura(at: time) == 0)
            #expect(burst.plateRings(at: time).allSatisfy { $0.spread == 0 })
        }
        #expect(burst.plateRings(at: 0.3)[0].strength > 0.9)
    }

    @Test func aCalmClickKeepsTheLegendInPlace() {
        let burst = Self.burst(calm: true)
        for time in stride(from: 0, through: burst.duration, by: 0.05) {
            #expect(burst.oldLegend(0, at: time).opacity == 0 && burst.newLegend(0, at: time).opacity == 1)
        }
        #expect(burst.newLegend(0, at: 0.25).heat > 0.5 && burst.newLegend(0, at: burst.duration).heat < 0.01)
    }

    @Test func everyEffectComesUpAndNeverTwiceInARow() {
        var seen: Set<MagicKeyBurst.Effect> = [], last: MagicKeyBurst.Effect?
        for _ in 0..<200 {
            let next = MagicKeyBurst.Effect.next(after: last)
            #expect(next != last)
            seen.insert(next)
            last = next
        }
        #expect(seen == Set(MagicKeyBurst.Effect.allCases))
    }

    @Test(arguments: [MagicKeyBurst.Effect.wave, .beam]) func aClickKeepsTheSymbolWhereItIsAndTheLightCrossesTheRow(effect: MagicKeyBurst.Effect) throws {
        let burst = Self.burst(effect: effect)
        for time in stride(from: 0, through: burst.duration, by: 0.05) {
            #expect(burst.oldLegend(0, at: time).opacity == 0 && burst.newLegend(0, at: time).opacity == 1 && burst.newLegend(0, at: time).scale == 1)
        }
        let early = try #require(burst.sweep(at: 0.35)?.front), late = try #require(burst.sweep(at: 0.9)?.front)
        #expect(early < late && late > burst.plate.maxX + burst.reach * 0.6)
        #expect(burst.sweep(at: 0) == nil && burst.sweep(at: burst.duration) == nil)
        #expect(burst.rowWaves(at: burst.duration).isEmpty && burst.beam(at: burst.duration) == nil)
        #expect(burst.beamSparks(at: burst.duration, from: .zero).isEmpty)
    }

    @Test(arguments: [MagicKeyBurst.Effect.wave, .beam]) func aCombinationLightsItsKeysBeforeTheLightLeaves(effect: MagicKeyBurst.Effect) {
        let burst = Self.burst(to: Self.chord, changed: true, effect: effect)
        #expect(burst.capRing(0, at: 0.1).strength > 0.9 && burst.capRing(1, at: 0.27).strength > 0.9)
        #expect(burst.rowWaves(at: 0.28).isEmpty && burst.beam(at: 0.28) == nil && burst.sweep(at: 0.28) == nil)
        #expect(burst.sweep(at: 0.9) != nil)
    }

    @MainActor @Test func aReplacedRunsLightOnTheWordsFadesAway() throws {
        let wave = Self.burst(effect: .wave), replaced = MagicKeyBurstRun(burst: wave, startedAt: 0, replacedAt: 0.5)
        let next = MagicKeyBurstRun(burst: Self.burst(), startedAt: 0.5)
        func brightest(_ time: Double) -> Double {
            MagicKeyBurstView.sweeps(of: [replaced, next], at: time).flatMap(\.stops).map(\.strength).max() ?? 0
        }
        let before = try #require(wave.sweep(at: 0.5)?.stops.map(\.strength).max())
        #expect(brightest(0.5) == before && brightest(0.58) > 0.2 && brightest(0.58) < before * 0.7 && brightest(0.66) < 0.01)
    }

    @MainActor @Test(arguments: [true, false]) func theRowIsLitByTheWaveAndTheBeamOnly(dark: Bool) throws {
        let size = CGSize(width: 640, height: 100), row = MagicKeyRowLight(frame: CGRect(origin: .zero, size: size))
        for effect in MagicKeyBurst.Effect.allCases {
            let burst = MagicKeyBurst(from: Self.single, to: Self.single, changed: false, calm: false, effect: effect, reach: 554, seed: 7)
            let context = try Self.canvas(size)
            var lit = false, slowest = Duration.zero
            for time in stride(from: 0, to: burst.duration, by: 0.1) {
                context.clear(CGRect(origin: .zero, size: size))
                slowest = max(slowest, ContinuousClock().measure {
                    row.draw(burst, at: time, strength: 1, around: burst.plate.offsetBy(dx: 10, dy: 17), palette: MagicKeyBurstPalette(dark: dark), in: context)
                })
                if !Self.isBlank(context) { lit = true }
            }
            #expect(lit == (effect != .stardust), "\(effect)")
            #expect(slowest < .milliseconds(200), "\(effect): a frame took \(slowest)")
        }
    }

    @Test func anEmptyLegendStillPlays() {
        let blank = [MagicKeyBurst.Key(cap: Self.single[0].cap, legend: CGMutablePath())]
        #expect(!Self.burst(from: blank, to: blank).streaks(at: 0.5).isEmpty)
        #expect(Self.burst(from: [], to: []).streaks(at: 0.5).isEmpty)
    }

    @MainActor @Test(arguments: [true, false]) func aFrameIsDrawnInItsRoom(dark: Bool) throws {
        let view = MagicKeyBurstView(over: NSView(), on: MagicKeyStageView(), row: MagicKeyRowLight(), dark: dark) { _ in }
        for burst in Self.every() {
            let size = burst.plate.insetBy(dx: -MagicKeyBurstView.room, dy: -MagicKeyBurstView.room).size
            let context = try Self.canvas(size)
            context.translateBy(x: MagicKeyBurstView.room, y: MagicKeyBurstView.room)
            var slowest = Duration.zero
            for time in stride(from: 0, to: burst.duration, by: 0.1) {
                context.clear(CGRect(x: -MagicKeyBurstView.room, y: -MagicKeyBurstView.room, width: size.width, height: size.height))
                slowest = max(slowest, ContinuousClock().measure { view.draw(burst, at: time, strength: 1, legends: true, in: context) })
                #expect(!Self.isBlank(context), "nothing is drawn at \(time)")
                #expect(Self.brightestAtTheEdge(context) < 16, "the light is cut off at \(time)")
            }
            #expect(slowest < .milliseconds(200), "a frame took \(slowest)")
        }
    }

    static func canvas(_ size: CGSize) throws -> CGContext {
        let context = try #require(CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 2, y: 2)
        return context
    }

    static func brightestAtTheEdge(_ context: CGContext) -> UInt8 {
        guard let data = context.data else { return .max }
        let bytes = UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height)
        func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[y * context.bytesPerRow + x * 4 + 3] }
        let rows = (0..<context.width).map { max(alpha($0, 0), alpha($0, context.height - 1)) }
        let columns = (0..<context.height).map { max(alpha(0, $0), alpha(context.width - 1, $0)) }
        return (rows + columns).max() ?? .max
    }

    static func isBlank(_ context: CGContext) -> Bool {
        guard let data = context.data else { return true }
        return UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height).allSatisfy { $0 == 0 }
    }
}
