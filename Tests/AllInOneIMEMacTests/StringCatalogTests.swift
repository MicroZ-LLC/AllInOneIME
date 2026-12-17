import Foundation
import Testing

/// The macOS app's String Catalog, Resources/Localizable.xcstrings (the app's own text; the core's is in the core's
/// checkout), as the core's is checked (InterfaceTextTests).
struct StringCatalogTests {
    /// The repository root (this file is Tests/AllInOneIMEMacTests/StringCatalogTests.swift).
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let catalog = root.appendingPathComponent("Resources/Localizable.xcstrings")

    @Test func catalogTranslationsFit() throws {
        try StringCatalogCheck.translationsFit(Self.catalog)
    }

    /// Every interface language has every key in use, and its placeholders are the English's; French is spaced as French.
    @Test func everyLanguageHasEveryKey() throws {
        try StringCatalogCheck.everyKeyTranslated(Self.catalog)
        try StringCatalogCheck.placeholdersMatch(Self.catalog)
        try StringCatalogCheck.frenchSpacing(Self.catalog)
    }
}
