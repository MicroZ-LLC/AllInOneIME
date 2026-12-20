import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@MainActor
struct HostDraftReplayTests {
    @Test(arguments: HostProfile.allCases)
    func aCommandDraftNeverReachesTheClient(_ profile: HostProfile) throws {
        let keys = "@question what is the plan for today".map { "TYPE \"\($0)\"\nEXPECT doc \"Hi\\n\"\nEXPECT marked none" }
        let scenario = try HostCase.parse("""
            LANG english
            TEXT "Hi\\n|"
            \(keys.joined(separator: "\n"))
            EXPECT preedit "question › what is the plan for today"
            EXPECT panel shown
            KEY escape
            EXPECT doc "Hi\\n"
            """, source: "draft")
        let replayer = HostScenarioTests.replay(scenario, on: profile)
        #expect(replayer.client.marks.allSatisfy(\.isEmpty) && replayer.client.inserts.isEmpty,
                "marked \(replayer.client.marks), put in \(replayer.client.inserts)")
    }

    @Test(arguments: HostProfile.allCases)
    func aLongPasteIntoADraftNeverReachesTheClient(_ profile: HostProfile) throws {
        let pasted = String(String(repeating: "第一行 the first line of a long note, 0123456789.\n", count: 60).prefix(2000))
        let scenario = try HostCase.parse("""
            LANG english
            TEXT "Hi\\n|"
            TYPE "@improve "
            KEY cmd+v
            EXPECT doc "Hi\\n"
            EXPECT marked none
            EXPECT panel shown
            """, source: "paste")
        let replayer = HostReplayer(scenario, profile: profile)
        replayer.clipboard = .text(pasted)
        replayer.run()
        #expect(replayer.failures.isEmpty, "\(replayer.failures)")
        let input = replayer.panel?.input.map { $0.prompt + $0.text } ?? ""
        #expect(input.hasPrefix("improve › 第一行") && input.count > 1000, "\(input.prefix(40))")
        #expect(replayer.client.marks.allSatisfy(\.isEmpty) && replayer.client.inserts.isEmpty,
                "marked \(replayer.client.marks.map { $0.prefix(20) }), put in \(replayer.client.inserts.map { $0.prefix(20) })")
    }
}
