import Foundation
import Testing

struct AuditCLanguagePackSizeTests {
    @Test func settingsShowsTheSizeTheManagerKeeps() throws {
        let settings = try AuditCSource.code("Sources/AllInOneIME/SettingsWindow.swift")
        let measured = Self.storeSizes(in: settings).map { AuditCSource.line(at: $0, in: settings) }
        #expect(measured.isEmpty, "measured in a view body, on the main thread: \(measured)")
        #expect(settings.contains("sizeText("), "Settings doesn't show the size the manager keeps (sizeText)")
    }

    @Test func theManagerMeasuresOffTheMainThread() throws {
        let packs = try AuditCSource.code("Sources/AllInOneIME/LanguagePacks.swift")
        #expect(packs.contains("func sizeText("), "LanguagePackManager has no sizeText(_:)")
        let measures = Self.storeSizes(in: packs)
        #expect(!measures.isEmpty, "LanguagePacks.swift never measures a pack (the store's size(_:))")
        let onMain = measures.filter { !AuditCSource.isOffMain($0, in: packs) }.map { AuditCSource.line(at: $0, in: packs) }
        #expect(onMain.isEmpty, "measured on the main thread: \(onMain)")
    }

    static func storeSizes(in code: String) -> [String.Index] {
        AuditCSource.positions(of: ".size(", in: code).filter { dot in
            let reversedName = code[..<dot].reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            return String(reversedName.reversed()).lowercased().contains("store")
        }
    }
}
