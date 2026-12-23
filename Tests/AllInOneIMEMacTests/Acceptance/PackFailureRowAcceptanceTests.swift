import Foundation
import Testing

struct PackFailureRowAcceptanceTests {
    @Test func theRowInSettingsSaysWhetherThePackIsThere() throws {
        let report = try ControllerOffMainChild.run("round-pack-failure")
        let missing = report["notInstalled"] ?? "", installed = report["installed"] ?? ""
        #expect(missing.contains("The Korean language pack didn't download"), "\(report)")
        #expect(!missing.contains("wasn't updated"), "\(report)")
        #expect(installed.contains("The Korean language pack wasn't updated"), "\(report)")
        #expect(!installed.contains("didn't download"), "\(report)")
        for row in [missing, installed] { #expect(!row.contains("Error Domain") && !row.contains("Code="), "\(report)") }
    }

    static let harness = #"""

    @MainActor
    enum PackFailureRound {
        final class Unplugged: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
            override func stopLoading() {}
        }

        static let pack = LanguagePack.koreanHangul

        static func run() {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [Unplugged.self]
            LanguagePackManager.shared.library = LanguagePackLibrary(baseURL: URL(string: "https://packs.test/")!, configuration: configuration)
            CodingRound.openSettings()
            fail("notInstalled")
            do { try install() } catch { exit(3) }
            fail("installed")
        }

        static func fail(_ key: String) {
            LanguagePackManager.shared.download(pack)
            OffMain.pump(15) { if case .failed = LanguagePackManager.shared.state(pack) { true } else { false } }
            OffMain.pump(1)
            OffMain.pump(15) { row().contains("Korean language pack") }
            OffMain.say(key, row())
        }

        static func row() -> String {
            guard let window = SettingsWindow.shared.window else { return "no window" }
            return CodingRound.nodes(window).flatMap { CodingRound.words($0) }.filter { $0.contains("language pack") || $0.contains("packs.test") || $0.contains("Error") }.joined(separator: " | ")
        }

        static func install() throws {
            let folder = UpdateRound.home.appendingPathComponent("korean", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in pack.requiredFiles { try Data("{}".utf8).write(to: folder.appendingPathComponent(name)) }
            _ = try LanguagePackStore().adopt(pack, from: folder, version: "0.9.0")
        }
    }
    """#
}
