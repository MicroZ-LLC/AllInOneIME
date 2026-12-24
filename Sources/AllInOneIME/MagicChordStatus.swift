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

    func recheck(config: Config?) {
        run(logsTaken: false) { config }
    }

    func recheckAtStart() {
        run(logsTaken: true) { try? Config.load(from: Config.defaultURL) }
    }

    private func run(logsTaken: Bool, load: @escaping @Sendable () -> Config?) {
        guard !frozen else { return }
        let takers = MacChordTakers.system
        Self.queue.async {
            let config = load()
            let result = MagicChordRecheck(switches: .system, takers: takers).run(config)
            if logsTaken, let chord = config?.magicChord, case let .taken(takers)? = result {
                let names = takers.map(\.name).joined(separator: ", ")
                Self.log.notice("magic key combination \(MagicChord.spokenName(chord, language: "en")) taken by \(names)")
            }
            Task { @MainActor in MagicChordStatus.shared.check = result }
        }
    }
}
