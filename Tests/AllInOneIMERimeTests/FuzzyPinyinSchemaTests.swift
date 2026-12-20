import Foundation
import Testing
@testable import AllInOneIMECore

struct FuzzyPinyinSchemaTests {
    static let schema = RimeFixture.sharedData.appendingPathComponent("rime_ice.schema.yaml")
    static var runs: Bool { RimeFixture.dataRequired || FileManager.default.fileExists(atPath: schema.path) }

    @Test(.enabled(if: runs, "no rime-ice schema in ThirdParty/rime-data or $ALLINONEIME_THIRDPARTY/rime-data (make deps)"))
    func theRealSchemaHasRules() throws {
        guard let text = try? String(contentsOf: Self.schema, encoding: .utf8) else {
            Issue.record("no rime-ice schema at \(Self.schema.path) (make deps)")
            return
        }
        let rules = FuzzyPinyin.algebra(ofSchema: text)
        #expect(rules.contains("abbrev/^([a-z]).+$/$1/") && !rules.contains { $0.contains("#") || $0.hasPrefix("derive/^([zcs])h/$1/") })
    }
}
