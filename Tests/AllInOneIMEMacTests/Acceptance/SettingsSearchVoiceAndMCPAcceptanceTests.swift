import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsSearchVoiceAndMCPAcceptanceTests {
    static let voice = ["microphone", "dictation", "语音", "麦克风", "听写"]

    @Test(arguments: voice + ["Microphone", "voice typing"], ["en", "zh-Hans"])
    func theSettingsSearchFindsVoiceTyping(_ query: String, _ language: String) throws {
        for ai in ["hosted", "cli"] {
            let found = try SettingsSearchVoiceAndMCPChild.found(query, language, ai)
            #expect(found.contains("voiceInput common"), "\(query) with \(ai) finds \(found)")
        }
    }

    @Test(arguments: ["MCP", "mcp"], ["en", "zh-Hans"])
    func theSettingsSearchFindsTheMCPServersOfACLIWithASession(_ query: String, _ language: String) throws {
        let found = try SettingsSearchVoiceAndMCPChild.found(query, language, "cli")
        #expect(found.contains("mcpServers connection"), "\(query) finds \(found)")
    }

    @Test(arguments: ["en", "zh-Hans"])
    func withoutSuchACLIThereAreNoMCPServersToFind(_ language: String) throws {
        let found = try SettingsSearchVoiceAndMCPChild.found("MCP", language, "hosted")
        #expect(!found.contains { $0.hasPrefix("mcpServers") }, "\(found)")
    }
}

private enum SettingsSearchVoiceAndMCPChild {
    static let report: Result<[String: String], Error> = Result {
        let executable = try MagicKeyNamed.compile("AllInOneIME", harness: MagicKeyNamedHarness.shared + harness,
                                                   until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
        let result = try ReviewUI076Process.run(executable, try MagicKeyNamed.arguments([]), repository: MagicKeyNamed.repository, timeout: 60) { _ in }
        guard result.status == 0 else { throw MagicKeyNamed.Failure(description: "the child failed (exit \(result.status)):\n\(result.output)") }
        return ReviewUI076Process.values(result.output)
    }

    static func found(_ query: String, _ language: String, _ ai: String) throws -> [String] {
        let told = try report.get()["\(language).\(ai).\(query)"]
        return try #require(told, "\(query) wasn't searched").split(separator: "\n").map(String.init)
    }

    static let harness = #"""

MainActor.assumeIsolated {
    let queries = ["microphone", "Microphone", "dictation", "voice typing", "语音", "麦克风", "听写", "MCP", "mcp"]
    for language in ["en", "zh-Hans"] {
        speak(language)
        for (name, ai) in [("hosted", AIChoice.provider(.hosted)), ("cli", AIChoice.cli(.claude))] {
            var config = Config.default
            config.setOrder([Language.chinese, .english])
            config.ai = ai
            for query in queries {
                let found = SettingsSpot.search(query, trigger: config.commandTrigger, config: config)
                emit("\(language).\(name).\(query)", found.map { "\($0.rawValue) \($0.page.rawValue)" }.joined(separator: "\n"))
            }
        }
    }
}
fflush(stdout)
exit(0)

"""#
}
