import AllInOneIMECore

public struct MagicChordRecheck: Sendable {
    let switches: MagicChordSwitches
    let takers: any MagicChordTakers

    public init(switches: MagicChordSwitches, takers: any MagicChordTakers) {
        self.switches = switches
        self.takers = takers
    }

    public func run(_ config: Config?) -> MagicChordCheck? {
        guard let config else { return nil }
        _ = switches.restore(keeping: config.magicChord)
        return config.magicChord.map {
            MagicChord.check($0, actionKey: config.actionKey, takers: takers.takers(of: $0).filter { !$0.isApp })
        }
    }
}
