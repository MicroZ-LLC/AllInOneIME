import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation

enum RecentMessagesReader {
    static let lastLook: TimeInterval = 0.24
    static let perCall: TimeInterval = 0.05

    static func reader(for app: String?) -> Autocomplete.MessagesReader? {
        guard let app, !FrontContextReader.isOwn(app), !mustBeWoken(app) else { return nil }
        let made = ProcessInfo.processInfo.systemUptime
        return { stopped in read(app: app, made: made, stopped: stopped) }
    }

    private static func mustBeWoken(_ app: String) -> Bool {
        ChromiumApps.brandedChats.contains(app.lowercased()) || AllInOneIMEInputController.chromiumApps.isWebViewHost(app)
            || ChatAppReaders.wakes(app)
    }

    private static func read(app: String, made: TimeInterval, stopped: @escaping @Sendable () -> Bool) -> [ChatTranscript.Message] {
        let start = ProcessInfo.processInfo.systemUptime
        guard !stopped(), let pid = FocusedField.process(of: app), !FocusedField.isOwn(pid) else { return [] }
        PageContextReader.boundCalls()
        let application = AXUIElementCreateApplication(pid)
        return RecentMessages.read(
            AXTree(deadline: start + Autocomplete.messagesBudget, stopped: stopped), app: app,
            focused: {
                ConversationReader.element(application, kAXFocusedUIElementAttribute, by: start + lastLook, perCall: perCall)
            },
            refused: {
                stopped() || !AXIsProcessTrusted() || SecureInput.isOn || touched(since: made)
            })
    }

    private static func touched(since made: TimeInterval) -> Bool {
        RecentInput.shared.used([.button, .key], within: ProcessInfo.processInfo.systemUptime - made)
    }
}
