import Foundation
import Testing

/// Settings measured an installed language pack's size on disk (`LanguagePackStore.size(_:)`, a walk over its thousands of
/// files) in SwiftUI view bodies on the main thread, each time the view was drawn (`packs.store.size(pack)` in
/// SettingsWindow.swift: the pack chip's `packInfo`, the two remove-pack dialogs; H22). `LanguagePackManager` now keeps
/// each pack's size, measured off the main thread, and Settings shows `packs.sizeText(pack)` (a placeholder until it's
/// measured). Read from the input method's sources (its executable target can't be linked into a test).
struct AuditCLanguagePackSizeTests {
    /// Settings measures no pack: it shows the size the manager keeps.
    @Test func settingsShowsTheSizeTheManagerKeeps() throws {
        let settings = try AuditCSource.code("Sources/AllInOneIME/SettingsWindow.swift")
        let measured = Self.storeSizes(in: settings).map { AuditCSource.line(at: $0, in: settings) }
        #expect(measured.isEmpty, "measured in a view body, on the main thread: \(measured)")
        #expect(settings.contains("sizeText("), "Settings doesn't show the size the manager keeps (sizeText)")
    }

    /// The manager has `sizeText(_:)`, and measures each pack's size off the main thread.
    @Test func theManagerMeasuresOffTheMainThread() throws {
        let packs = try AuditCSource.code("Sources/AllInOneIME/LanguagePacks.swift")
        #expect(packs.contains("func sizeText("), "LanguagePackManager has no sizeText(_:)")
        let measures = Self.storeSizes(in: packs)
        #expect(!measures.isEmpty, "LanguagePacks.swift never measures a pack (the store's size(_:))")
        let onMain = measures.filter { !AuditCSource.isOffMain($0, in: packs) }.map { AuditCSource.line(at: $0, in: packs) }
        #expect(onMain.isEmpty, "measured on the main thread: \(onMain)")
    }

    /// Where `code` asks the store for a pack's size: `.size(` on a name with "store" in it (`store.size(`,
    /// `self.store.size(`, `packStore.size(`).
    static func storeSizes(in code: String) -> [String.Index] {
        AuditCSource.positions(of: ".size(", in: code).filter { dot in
            let reversedName = code[..<dot].reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            return String(reversedName.reversed()).lowercased().contains("store")
        }
    }
}
