import Foundation
import Testing

@Suite struct HandoffLaunchTests {
    static let session = ["CLAUDE_PID", "CLAUDE_EFFORT", "AI_AGENT", "CLAUDE_PROJECT_DIR", "CLAUDE_PLUGIN_ROOT",
                          "CLAUDE_PLUGIN_DATA", "CLAUDE_BG_SOURCE", "CLAUDE_BRIDGE_REATTACH_SESSION", "CLAUDECODE",
                          "CLAUDE_CODE_SESSION_ID", "CLAUDE_CODE_ENTRYPOINT"]
    static let configuration = ["CLAUDE_CONFIG_DIR": "/fake/claude config", "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "73",
                                "CLAUDE_STREAM_IDLE_TIMEOUT_MS": "123456", "CLAUDE_ENV_FILE": "/fake/env file",
                                "ANTHROPIC_BASE_URL": "http://fake.invalid", "ANTHROPIC_MODEL": "fake-model",
                                "AWS_PROFILE": "fake-profile"]

    static let started: Result<HandoffChild.Started, Error> = Result {
        let home = try HandoffChild.makeHome()
        let handoffs = try HandoffChild.handOff("launch", [home.program("my-agent")], in: home)
        let script = try #require(handoffs.scripts.first)
        let outer = Dictionary(uniqueKeysWithValues: session.map { ($0, "fake-\($0.lowercased())") })
        return try HandoffChild.start(script, fake: "my-agent", in: home, adding: outer.merging(configuration) { $1 })
    }

    @Test func anOuterAgentsSessionVariablesDontReachTheStartedAgent() throws {
        let started = try Self.started.get()
        let leaked = Self.session.filter(started.names.contains)
        #expect(leaked == [], "the started program still sees the outer session's \(leaked.joined(separator: ", "))")
    }

    @Test func theUsersConfigurationReachesTheStartedAgentUnchanged() throws {
        let started = try Self.started.get()
        for (name, value) in Self.configuration.sorted(by: { $0.key < $1.key }) {
            #expect(started.values[name] == value, "\(name)")
        }
    }
}
