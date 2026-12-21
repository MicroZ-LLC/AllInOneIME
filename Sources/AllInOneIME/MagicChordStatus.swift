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

    func recheck(model: SettingsModel) {
        recheck(config: model.loadError == nil ? model.config : nil)
    }

    func recheck(config: Config?, atStart: Bool = false) {
        guard !frozen else { return }
        let chord = config?.magicChord
        let takers = RememberedChordTakers(live: MacChordTakers.system, unseen: UserDefaultsUnseenChordStore())
        Self.queue.async {
            let result = MagicChordRecheck(switches: .system, takers: takers).run(config)
            if atStart, let chord, case let .taken(takers)? = result {
                let names = takers.map(\.name).joined(separator: ", ")
                Self.log.notice("magic key combination \(MagicChord.spokenName(chord, language: "en")) taken by \(names)")
            }
            Task { @MainActor in MagicChordStatus.shared.check = result }
        }
    }
}
