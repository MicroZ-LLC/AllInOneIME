import Foundation

enum UpdateRoundHarness {
    static let swift = """
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import SwiftUI

    @MainActor
    enum UpdateRound {
        static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? "/nonexistent")

        static func run(_ way: String) {
            UpdateController.shared.checksInBackground = false
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            switch way {
            case "round-quiet": QuietRound.run()
            case "round-agent-rule": QuietRound.agentRule()
            case "round-agent-new": QuietRound.agentTold(hours: 1)
            case "round-agent-old": QuietRound.agentTold(hours: 25)
            case "round-results-run": ResultsRound.finishedRun()
            case "round-results-keep": ResultsRound.keep()
            case "round-results-open": ResultsRound.openLater()
            case "round-results-dots": ResultsRound.openDots()
            case "round-results-memory": ResultsRound.openFromMemory()
            case "round-results-age": ResultsRound.age()
            case "round-settings": SettingsRound.run()
            case "round-coding": CodingRound.run()
            case "round-pack-failure": PackFailureRound.run()
            default: exit(3)
            }
        }
    }

    """ + AutomaticUpdateQuietAcceptanceTests.harness + ScriptResultsAcceptanceTests.harness
        + SettingsFileMagicKeyAcceptanceTests.harness + CodingLanguageListsAcceptanceTests.harness
        + PackFailureRowAcceptanceTests.harness
}
