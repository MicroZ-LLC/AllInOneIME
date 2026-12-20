import AllInOneIMECore
import Foundation

public protocol UnseenChordStore: Sendable {
    func load() -> KeyShortcut?
    func save(_ chord: KeyShortcut?)
}

public struct UserDefaultsUnseenChordStore: UnseenChordStore {
    static let key = "magicChordUnseen"

    public init() {}

    public func load() -> KeyShortcut? {
        guard let data = UserDefaults.standard.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(KeyShortcut.self, from: data)
    }

    public func save(_ chord: KeyShortcut?) {
        guard let chord, let data = try? JSONEncoder().encode(chord) else {
            return UserDefaults.standard.removeObject(forKey: Self.key)
        }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}

public struct RememberedChordTakers: MagicChordTakers {
    let live: any MagicChordTakers
    let unseen: any UnseenChordStore

    public init(live: any MagicChordTakers, unseen: any UnseenChordStore) {
        self.live = live
        self.unseen = unseen
    }

    public func takers(of chord: KeyShortcut) -> [MagicChordTaker] {
        let found = live.takers(of: chord)
        guard found.isEmpty, let remembered = unseen.load(), MagicChordSwitches.samePhysicalKey(remembered, chord) else { return found }
        return [MagicChordTaker(kind: .unknownApp, name: "")]
    }
}
