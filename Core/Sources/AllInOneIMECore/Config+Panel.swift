import Foundation

/// How the candidate panel's settings, its layout (`Config.candidateLayout`), its key hints (`Config.keyHints`) and
/// whether the Mac's Text Replacements are among its candidates (`Config.textReplacements`), are read from a config file
/// and written to it: out of `init(from:)` and `encode(to:)`, already long.
extension Config {
    /// The layout, the key hints and Text Replacements in `c`. Not chosen (a file from before the setting) or a layout a
    /// later version added: `d`'s, in a row; a switch not there (a file from before it): `d`'s, on.
    static func decodePanel(_ c: KeyedDecodingContainer<CodingKeys>, default d: Config) throws -> (CandidateArrangement, Bool, Bool) {
        let layout = (try? c.decodeIfPresent(CandidateArrangement.self, forKey: .candidateLayout)).flatMap { $0 } ?? d.candidateLayout
        return (layout, try c.decodeIfPresent(Bool.self, forKey: .keyHints) ?? d.keyHints,
                try c.decodeIfPresent(Bool.self, forKey: .textReplacements) ?? d.textReplacements)
    }

    /// The layout and, only once turned off, the key hints and Text Replacements: a file from before a switch doesn't gain
    /// its key.
    func encodePanel(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        try c.encode(candidateLayout, forKey: .candidateLayout)
        if !keyHints { try c.encode(keyHints, forKey: .keyHints) }
        if !textReplacements { try c.encode(textReplacements, forKey: .textReplacements) }
    }
}
