import Foundation
import AllInOneIMECore
import Testing

@Suite struct HandoffLaunchTests {
    static let session = ["CLAUDE_PID", "CLAUDE_EFFORT", "AI_AGENT", "CLAUDE_PROJECT_DIR", "CLAUDE_PLUGIN_ROOT",
                          "CLAUDE_PLUGIN_DATA", "CLAUDE_BG_SOURCE", "CLAUDE_BRIDGE_REATTACH_SESSION", "CLAUDECODE",
                          "CLAUDE_CODE_SESSION_ID", "CLAUDE_CODE_ENTRYPOINT"]
    static let configuration = ["CLAUDE_CONFIG_DIR": "/fake/claude config", "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "73",
                                "CLAUDE_STREAM_IDLE_TIMEOUT_MS": "123456", "CLAUDE_ENV_FILE": "/fake/env file",
                                "ANTHROPIC_BASE_URL": "http://fake.invalid", "ANTHROPIC_MODEL": "fake-model",
                                "AWS_PROFILE": "fake-profile"]

    static let settings = Set(SessionAgent.environmentVariables.filter { $0.hasPrefix("CLAUDE_CODE_") })
    static let others = ["CLAUDE_CODE_SSE_PORT", "CLAUDE_CODE_EFFORT_LEVEL", "CLAUDE_CODE_USE_BEDROCK_OUTER", "CLAUDE_CODE_USE",
                         "CLAUDE_CODE_oauth_token", "CLAUDE_CODE_"]

    static func value(_ name: String) -> String { "fake \(name.lowercased()) * $HOME" }

    static let started: Result<HandoffChild.Started, Error> = Result {
        let home = try HandoffChild.makeHome()
        let handoffs = try HandoffChild.handOff("launch", [home.program("my-agent")], in: home)
        let script = try #require(handoffs.scripts.first)
        let outer = Dictionary(uniqueKeysWithValues: (session + others + settings).map { ($0, value($0)) })
        return try HandoffChild.start(script, fake: "my-agent", in: home, adding: outer.merging(configuration) { $1 })
    }

    @Test func anOuterAgentsSessionVariablesDontReachTheStartedAgent() throws {
        let started = try Self.started.get()
        let leaked = Self.session.filter(started.names.contains)
        #expect(leaked == [], "the started program still sees the outer session's \(leaked.joined(separator: ", "))")
    }

    @Test func theSettingsOfTheUsersOwnAgentStay() throws {
        let started = try Self.started.get()
        #expect(Self.settings.isSuperset(of: ["CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_OAUTH_TOKEN"]))
        for name in Self.settings.sorted() {
            #expect(started.values[name] == Self.value(name), "\(name)")
        }
    }

    @Test func everyOtherClaudeCodeVariableIsRemoved() throws {
        let started = try Self.started.get()
        #expect(started.names.filter { $0.hasPrefix("CLAUDE_CODE_") && !Self.settings.contains($0) }.sorted() == [])
    }

    @Test func whatTheUserWentOnFromNeverGoesToTerminal() throws {
        let home = try HandoffChild.makeHome()
        let handoffs = try HandoffChild.handOff("launch-after-one-given-up", [home.program("my-agent")], in: home)
        let left = try FileManager.default.contentsOfDirectory(atPath: home.temporary.appendingPathComponent("AllInOneIME").path)
        #expect(left == handoffs.scripts.map(\.lastPathComponent) && left.count == 1, "it went there, or its script stays: \(handoffs.scripts) \(left)")
    }

    @Test func theUsersConfigurationReachesTheStartedAgentUnchanged() throws {
        let started = try Self.started.get()
        for (name, value) in Self.configuration.sorted(by: { $0.key < $1.key }) {
            #expect(started.values[name] == value, "\(name)")
        }
    }
}
