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
            default: exit(3)
            }
        }
    }

    """ + AutomaticUpdateQuietAcceptanceTests.harness
}
