import AllInOneIMECore
import Foundation

public enum LegacyLearned {
    public static let typosKey = "typeOutNoTyposApps"
    public static var picksURL: URL { CorePaths.dataDir.appendingPathComponent("suggestion-picks.json") }

    public enum Outcome: Equatable, Sendable {
        case nothingToMove
        case moved(typosOff: Int, picks: Int)
        case failed
    }

    @discardableResult
    public static func move(into store: LearnedStore, defaults: UserDefaults = .standard, picksURL: URL = picksURL) -> Outcome {
        let typos = defaults.stringArray(forKey: typosKey) ?? []
        let hasPicks = FileManager.default.fileExists(atPath: picksURL.path)
        guard !typos.isEmpty || hasPicks || defaults.object(forKey: typosKey) != nil else { return .nothingToMove }
        let picks = (try? Data(contentsOf: picksURL)).flatMap { try? JSONDecoder().decode([SuggestionPick].self, from: $0) } ?? []
        guard store.moveIn(typosOff: typos, picks: picks) else { return .failed }
        defaults.removeObject(forKey: typosKey)
        if hasPicks { try? FileManager.default.removeItem(at: picksURL) }
        return .moved(typosOff: typos.count, picks: picks.count)
    }
}
