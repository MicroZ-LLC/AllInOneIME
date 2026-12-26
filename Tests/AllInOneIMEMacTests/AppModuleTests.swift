import Foundation
import Testing

struct AppModuleTests {
    static let repository = CoreCheckout.repository
    static let sources = repository.appendingPathComponent("Sources/AllInOneIME")

    static func app() throws -> [String] {
        try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
    }

    @Test func theWholeAppWithAChildOfItsOwnSharesTheModule() throws {
        let app = try Self.app()
        let split = try #require(AppModule.split(["-j", "3", "/child/main.swift", "/child/Fake.swift"] + app, repository: Self.repository))
        #expect(split.app == app)
        #expect(split.own == ["/child/main.swift", "/child/Fake.swift"])
        #expect(split.flags.isEmpty)
    }

    @Test func aFlagOfTheCompilerIsPartOfTheModule() throws {
        let sources = try ["-enable-actor-data-race-checks", "/child/main.swift"] + Self.app()
        #expect(try #require(AppModule.split(sources, repository: Self.repository)).flags == ["-enable-actor-data-race-checks"])
    }

    @Test func aChangedCopyAMissingFileOrAnUnknownFlagGoesTheOldWay() throws {
        let app = try Self.app()
        #expect(AppModule.split(["/child/main.swift", "/child/TerminalLauncher.swift"]
                                + app.filter { !$0.hasSuffix("/TerminalLauncher.swift") }, repository: Self.repository) == nil)
        #expect(AppModule.split(["/child/main.swift"] + app.dropLast(), repository: Self.repository) == nil)
        #expect(AppModule.split(["-DOTHER", "/child/main.swift"] + app, repository: Self.repository) == nil)
        #expect(AppModule.split(["/child/main.swift"], repository: Self.repository) == nil)
    }

    @Test func aChildsFileKeepsItsNameAndItsLines() throws {
        let folder = TestScratch.temporary("app-module-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("main.swift")
        try "import AppKit\nprint(1)\n".write(to: file, atomically: true, encoding: .utf8)
        let own = try AppModule.importing([file.path])
        defer { try? FileManager.default.removeItem(at: own.folder) }
        let copy = try #require(own.files.first)
        #expect(copy.hasSuffix("/main.swift") && copy != file.path)
        #expect(try String(contentsOfFile: copy, encoding: .utf8)
            == "@testable import AppUnderTest\n#sourceLocation(file: \"\(file.path)\", line: 1)\nimport AppKit\nprint(1)\n")
    }
}
