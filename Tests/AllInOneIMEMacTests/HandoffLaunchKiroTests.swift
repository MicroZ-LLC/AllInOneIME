import Foundation
import Testing

@Suite struct HandoffLaunchTestsKiro {
    static let prompt = "Continue this: \"it's\" $HOME `id` $(id) \\ *\n\nsecond line 继续\n"

    private func started(_ way: String, _ name: String, _ argv: [String]? = nil,
                         in home: HandoffChild.Home) throws -> HandoffChild.Started {
        let handoffs = try HandoffChild.handOff(way, argv ?? [name], prompt: Self.prompt, in: home)
        return try HandoffChild.start(try #require(handoffs.scripts.first), fake: name, in: home)
    }

    @Test func continueInKiroStartsInItsOwnFolderBothTimes() throws {
        let home = try HandoffChild.makeHome()
        let handoffs = try HandoffChild.handOff("continue", ["kiro-cli", "chat"], prompt: Self.prompt, times: 2, in: home)
        #expect(!handoffs.kiroFolderExisted)
        #expect(HandoffChild.real(handoffs.kiroFolder).hasPrefix(HandoffChild.real(home.home.path) + "/"))
        #expect(handoffs.kiroFolder.hasSuffix("/kiro-continue"))
        try #require(handoffs.scripts.count == 2)
        for (turn, script) in handoffs.scripts.enumerated() {
            let started = try HandoffChild.start(script, fake: "kiro-cli", in: home)
            #expect(started.directory == HandoffChild.real(handoffs.kiroFolder), "hand-off \(turn + 1) started elsewhere")
            #expect(started.arguments.first == "chat")
            #expect(started.arguments.last == Self.prompt)
        }
        var isFolder: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: handoffs.kiroFolder, isDirectory: &isFolder) && isFolder.boolValue,
                "the folder isn't there after the hand-off")
        #expect(!FileManager.default.fileExists(atPath: handoffs.kiroFolder + "/.kiro"), "the folder holds a .kiro folder")
    }

    @Test(arguments: ["claude", "codex"])
    func continueInAnotherAgentStartsInHome(_ name: String) throws {
        let home = try HandoffChild.makeHome()
        let started = try started("continue", name, in: home)
        #expect(started.directory == HandoffChild.real(home.home.path))
        #expect(started.arguments == [Self.prompt])
    }

    @Test func continueInACustomAgentStartsInHome() throws {
        let home = try HandoffChild.makeHome()
        let started = try started("continue", "my-agent", [home.program("my-agent"), "run"], in: home)
        #expect(started.directory == HandoffChild.real(home.home.path))
        #expect(started.arguments == ["run", Self.prompt])
    }

    @Test func runInTerminalWithKiroStartsInHome() throws {
        let home = try HandoffChild.makeHome()
        let started = try started("terminal", "kiro-cli", ["kiro-cli", "chat"], in: home)
        #expect(started.directory == HandoffChild.real(home.home.path))
        #expect(started.arguments == ["chat", Self.prompt])
    }
}
