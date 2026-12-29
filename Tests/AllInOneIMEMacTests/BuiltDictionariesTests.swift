import AllInOneIMEMac
import Foundation
import Testing

struct BuiltDictionariesTests {
    private static func rimeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("built-dictionaries-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func onlyTheBuiltDictionariesLeaveTheRimeFolder() throws {
        let user = try Self.rimeFolder()
        defer { try? FileManager.default.removeItem(at: user) }
        let (build, learned) = (user.appendingPathComponent("build"), user.appendingPathComponent("rime_ice.userdb"))
        for folder in [build, learned] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        try Data("damaged".utf8).write(to: build.appendingPathComponent("rime_ice.table.bin"))
        try Data("learned".utf8).write(to: learned.appendingPathComponent("000003.log"))
        try Data("patch".utf8).write(to: user.appendingPathComponent("default.custom.yaml"))

        let setAside = try #require(try BuiltDictionaries.setAside(in: user))
        defer { try? FileManager.default.removeItem(at: setAside) }

        #expect(try FileManager.default.contentsOfDirectory(atPath: user.path).sorted() == ["default.custom.yaml", "rime_ice.userdb"])
        #expect(try Data(contentsOf: learned.appendingPathComponent("000003.log")) == Data("learned".utf8))
        #expect(try Data(contentsOf: setAside.appendingPathComponent("build/rime_ice.table.bin")) == Data("damaged".utf8))
    }

    @Test func nothingIsSetAsideBeforeTheDictionariesAreBuilt() throws {
        let user = try Self.rimeFolder()
        defer { try? FileManager.default.removeItem(at: user) }
        #expect(try BuiltDictionaries.setAside(in: user) == nil)
    }
}
