import AllInOneIMETestSupport
@testable import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing

struct WubiOverARestartRimeAcceptanceTests {
    static var runs: Bool { RimeWorker.scenario == nil && (WubiCaretRime.dataAvailable || RimeFixture.dataRequired) }

    @Test(.enabled(if: runs, "needs rime-ice, the Wubi data and OpenCC's data (make deps)"), arguments: scenarios.keys.sorted())
    func theLanguageStaysWithWubi(_ scenario: String) throws {
        let root = TestScratch.temporary("wubi-restart-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run(scenario, root: root)
    }

    private static func fields(_ scheme: PinyinScheme = .wubi, draft: String? = nil) throws -> [FieldWithLibrime] {
        let languages: [(start: Language, chosen: Language)] = [(.english, .english), (.english, .chinese), (.chinese, .english), (.chinese, .chinese)]
        return try languages.map { start, chosen in
            let field = try FieldWithLibrime(start: start, chosen: chosen, scheme: scheme)
            if let draft { try field.openDraft(draft) }
            return field
        }
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "wubi-restart": { root in
            try WubiCaretRime.start(root)
            let untouched = try fields()
            let touched = try BeforeTheNextKey.allCases.map { (event: $0, fields: try fields()) }
            try LibrimeRestart.deployedAgain.happen()
            for field in untouched { field.expect(field.language, "after the restart") }
            for (event, fields) in touched {
                for field in fields {
                    event.happen(in: field)
                    field.expect(field.language, "after \(event)")
                }
            }
        },
        "wubi-chosen-while-a-draft-is-open": { root in
            try WubiCaretRime.start(root)
            let fields = try fields(.full, draft: "@translate ")
            for field in fields {
                field.scheme = .wubi
                field.host.send(.configChanged)
            }
            try LibrimeRestart.deployedAgain.happen()
            for field in fields {
                field.host.press(FakeHost.escape)
                BeforeTheNextKey.anotherAppAndBack.happen(in: field)
                field.expect(field.language, "after a draft, with Wubi chosen meanwhile")
            }
        },
    ]
}
