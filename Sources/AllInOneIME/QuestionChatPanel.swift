import AllInOneIMECore
import AppKit

extension AllInOneIMEInputController {
    static func shortName(_ destination: ChatHandoff.Destination, picked: AgentKind = .claude, custom: [String] = []) -> String {
        SessionText.shortName(destination, picked: picked, custom: custom, language: UIText.language)
    }
}
