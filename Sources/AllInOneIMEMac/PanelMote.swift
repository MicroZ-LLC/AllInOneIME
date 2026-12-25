import QuartzCore

struct PanelMote {
    let layer = CALayer()
    private let along: Double
    private let across: Double
    private let travel: Double
    private let sway: Double
    private let life: Double
    private let phase: Double
    private let brightness: Double

    private static let floating = "float"

    static func scattered(_ count: Int = 32) -> [PanelMote] {
        var random = LightRandom(seed: .random(in: .min ... .max))
        return (0..<count).map { _ in PanelMote(random: &random) }
    }

    private init(random: inout LightRandom) {
        func share() -> Double { Double.random(in: 0..<1, using: &random) }
        along = 0.03 + 0.62 * pow(share(), 1.35)
        across = (share() < 0.5 ? -1 : 1) * 0.42 * pow(share(), 0.62)
        travel = 0.05 + 0.16 * share()
        sway = (share() - 0.5) * 7
        life = 3.5 + 5 * share()
        phase = share()
        brightness = min(0.45 + 0.9 * pow(share(), 1.4), 1) * pow(1 - along, 0.4)
        let side = 4 + 8 * pow(share(), 3)
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
    }

    func settle(in reach: CGSize) {
        layer.position = CGPoint(x: along * reach.width, y: across * reach.height)
        layer.opacity = 0
    }

    func float(at rate: CAFrameRateRange) {
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, brightness, brightness * 0.6, brightness, 0]
        let drift = CABasicAnimation(keyPath: "transform.translation")
        drift.fromValue = CGSize.zero
        drift.toValue = CGSize(width: travel * 160, height: sway)
        let both = CAAnimationGroup()
        both.animations = [fade, drift]
        both.duration = life
        both.repeatCount = .infinity
        both.timeOffset = phase * life
        both.preferredFrameRateRange = rate
        layer.add(both, forKey: Self.floating)
    }

    func stop() {
        layer.opacity = layer.presentation()?.opacity ?? 0
        layer.transform = layer.presentation()?.transform ?? CATransform3DIdentity
        layer.removeAnimation(forKey: Self.floating)
    }
}
