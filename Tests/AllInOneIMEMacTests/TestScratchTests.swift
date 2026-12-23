import Foundation
import Testing

@Suite(.removesItsScratch)
struct TestScratchTests {
    struct Failure: Error {}

    static func make() throws -> URL {
        let folder = TestScratch.temporary("test-scratch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("home"), withIntermediateDirectories: true)
        return folder
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func aSuitesFoldersGoWhenItEnds() async throws {
        let test = try #require(Test.current)
        nonisolated(unsafe) var made: URL?
        try await RemovesItsScratch().provideScope(for: test, testCase: nil) {
            let folder = try Self.make()
            made = folder
            #expect(Self.exists(folder), "removed while its suite runs")
        }
        #expect(!Self.exists(try #require(made)))
    }

    @Test func aSuitesFoldersGoWhenItThrows() async throws {
        let test = try #require(Test.current)
        nonisolated(unsafe) var made: URL?
        await #expect(throws: Failure.self) {
            try await RemovesItsScratch().provideScope(for: test, testCase: nil) {
                made = try Self.make()
                throw Failure()
            }
        }
        #expect(!Self.exists(try #require(made)))
    }

    @Test func whatAKilledRunMadeGoesWithoutIt() async throws {
        let (first, second) = (try Self.make(), try Self.make())
        let remover = try RemoverAfterDeath()
        remover.add(first.path)
        try await Task.sleep(for: .milliseconds(200))
        #expect(Self.exists(first), "removed while its run goes on")
        remover.ownerDied()
        let deadline = Date().addingTimeInterval(60)
        while Self.exists(first), Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!Self.exists(first))
        #expect(Self.exists(second), "a folder it wasn't told of")
    }

    @Test func onlyWhatIsInTheTemporaryDirectoryIsRemoved() {
        let temporary = FileManager.default.temporaryDirectory
        #expect(TestScratch.topFolder(of: temporary) == nil)
        #expect(TestScratch.topFolder(of: temporary.deletingLastPathComponent()) == nil)
        #expect(TestScratch.topFolder(of: temporary.appendingPathComponent("../elsewhere")) == nil)
        #expect(TestScratch.topFolder(of: URL(fileURLWithPath: "/Users")) == nil)
        #expect(TestScratch.topFolder(of: temporary.appendingPathComponent("a/b/c"))
            == temporary.standardizedFileURL.appendingPathComponent("a").path)
    }
}
