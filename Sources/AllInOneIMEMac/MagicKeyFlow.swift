import AllInOneIMECore

public enum MagicKeyFlow {
    public enum Button: Equatable, Sendable {
        case tryAnother
        case useAnyway
    }

    public static func buttons(for check: MagicChordCheck) -> [Button] {
        switch check {
        case .free: return []
        case .refused: return [.tryAnother]
        case let .taken(takers):
            return !takers.isEmpty && takers.allSatisfy { $0.canTurnOff || $0.isApp } ? [.tryAnother, .useAnyway] : [.tryAnother]
        }
    }

    public static func useAnyway(_ takers: [MagicChordTaker]) -> (ids: [Int], names: [String]) {
        var ids: [Int] = []
        var names: [String] = []
        for taker in takers {
            if case let .systemHotkey(takenIDs) = taker.kind {
                ids += takenIDs
                names.append(taker.name)
            }
        }
        return (ids, names)
    }
}

extension MagicChordTaker {
    public static func renamingPrimary(of takers: [MagicChordTaker], to name: String) -> [MagicChordTaker] {
        let chosen = primary(takers)
        return takers.map { $0 == chosen ? MagicChordTaker(kind: $0.kind, name: name) : $0 }
    }
}
