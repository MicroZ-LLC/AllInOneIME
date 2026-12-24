import Foundation
import Testing

struct StringCatalogTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let catalog = root.appendingPathComponent("Resources/Localizable.xcstrings")

    @Test func catalogTranslationsFit() throws {
        try StringCatalogCheck.translationsFit(Self.catalog)
    }

    @Test func everyLanguageHasEveryKey() throws {
        try StringCatalogCheck.everyKeyTranslated(Self.catalog)
        try StringCatalogCheck.placeholdersMatch(Self.catalog)
        try StringCatalogCheck.frenchSpacing(Self.catalog)
    }
}
