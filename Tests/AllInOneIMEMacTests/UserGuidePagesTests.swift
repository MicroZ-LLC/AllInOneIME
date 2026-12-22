import Foundation
import Testing
@testable import AllInOneIMECore

struct UserGuidePagesTests {
    static let docs = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("docs")

    static func pages(_ folder: String) throws -> Set<String> {
        let names = try FileManager.default.contentsOfDirectory(atPath: docs.appendingPathComponent(folder).path)
        return Set(names.filter { $0.hasSuffix(".md") && $0 != "README.md" }.map { String($0.dropLast(3)) })
    }

    @Test(arguments: ["guide/commands", "zh-CN/guide/commands"])
    func everyBuiltInCommandHasAPageAndNoPageIsLeftOver(folder: String) throws {
        #expect(try Self.pages(folder) == Set(Command.builtins.map(\.name)))
    }

    @Test(arguments: ["", "/features"])
    func bothLanguagesHaveTheSamePages(folder: String) throws {
        #expect(try Self.pages("guide" + folder) == Self.pages("zh-CN/guide" + folder))
    }
}
