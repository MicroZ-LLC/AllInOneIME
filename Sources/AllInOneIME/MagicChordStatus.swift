import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import os

@MainActor
final class MagicChordStatus: ObservableObject {
    static let shared = MagicChordStatus()
    static let queue = DispatchQueue(label: "com.allinoneime.magic-chord", qos: .userInitiated)

    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "MagicChord")

    @Published var check: MagicChordCheck?
    var frozen = false

    func recheck(config: Config, atStart: Bool = false) {
        guard !frozen else { return }
        let chord = config.magicChord, actionKey = config.actionKey
        Self.queue.async {
            _ = MagicChordSwitches.system.restore(keeping: chord)
            let result = chord.map { MagicChord.check($0, actionKey: actionKey, takers: MacChordTakers.system.takers(of: $0)) }
            if atStart, let chord, case let .taken(takers)? = result {
                let names = takers.map(\.name).joined(separator: ", ")
                Self.log.notice("magic key combination \(MagicChord.name(chord, language: "en")) taken by \(names)")
            }
            Task { @MainActor in MagicChordStatus.shared.check = result }
        }
    }
}
