import AllInOneIMECore
import Foundation

enum MagicKeyCoreCatalogSupport {
    static let candidates = [
        "Packages/allinoneime-core/Resources/Localizable.xcstrings",
        ".build/checkouts/AllInOneIME-Core/Resources/Localizable.xcstrings",
    ]

    static var url: URL? {
        let root = Cleanup079MacText.repository
        return candidates.map { root.appendingPathComponent($0) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static let tables: [String: [String: String]] = {
        guard let url, let data = try? Data(contentsOf: url) else { return [:] }
        return (try? StringCatalog.tables(from: data)) ?? [:]
    }()

    static func withCatalog<T>(_ body: () throws -> T) rethrows -> T {
        let previous = InterfaceText.lookup
        let tables = Self.tables
        InterfaceText.lookup = { key, language in tables[language]?[key] ?? previous(key, language) }
        defer { InterfaceText.lookup = previous }
        return try body()
    }
}
