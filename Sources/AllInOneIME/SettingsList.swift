import Foundation

enum SettingsList {
    private struct Row: Encodable {
        let id, page, title: String
        let note: String?
    }

    static func writeOrExit(to url: URL) {
        do {
            try write(to: url)
        } catch {
            FileHandle.standardError.write(Data("\(url.path): \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    private static func write(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let rows = SettingsSpot.allCases.map { Row(id: $0.rawValue, page: $0.page.rawValue, title: $0.title, note: $0.note) }
        try encoder.encode(rows).write(to: url)
    }
}
