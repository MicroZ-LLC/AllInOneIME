import AllInOneIMECore

public enum MagicKeyFlow {
    public enum Button: Equatable, Sendable {
        case tryAnother
        case useAnyway
    }

    public enum UseAnyway: Equatable, Sendable {
        case confirmTurnOff(ids: [Int], names: [String])
        case saveOnly
    }

    public static func buttons(for check: MagicChordCheck) -> [Button] {
        switch check {
        case .free: return []
        case .refused: return [.tryAnother]
        case .taken: return [.tryAnother, .useAnyway]
        }
    }

    public static func useAnyway(_ takers: [MagicChordTaker]) -> UseAnyway {
        var ids: [Int] = []
        var names: [String] = []
        for taker in takers {
            if case let .systemHotkey(takenIDs) = taker.kind {
                ids += takenIDs
                names.append(taker.name)
            }
        }
        return ids.isEmpty ? .saveOnly : .confirmTurnOff(ids: ids, names: names)
    }
}

public enum MagicKeyChoices {
    public static func characters(current: String) -> [String] {
        let presets = ["@", "~"]
        return presets.contains(current) ? presets : presets + [current]
    }
}
