import Foundation

/// How the settings of the window in front, whether @ reads it (`Config.agentPageContext`) and who the user is in it
/// (`Config.yourName`), are read from a config file and written to it: out of `init(from:)` and `encode(to:)`, already
/// long.
extension Config {
    /// The switch and the name in `c`; either not there (a file from before it): `d`'s.
    static func decodeFront(_ c: KeyedDecodingContainer<CodingKeys>, default d: Config) throws -> (Bool, String) {
        (try c.decodeIfPresent(Bool.self, forKey: .agentPageContext) ?? d.agentPageContext,
         try c.decodeIfPresent(String.self, forKey: .yourName) ?? d.yourName)
    }

    /// The switch, and the name only once given: a file from before the setting doesn't gain the key, and one emptied
    /// loses it.
    func encodeFront(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        try c.encode(agentPageContext, forKey: .agentPageContext)
        if !yourName.isEmpty { try c.encode(yourName, forKey: .yourName) }
    }
}
