import AllInOneIMECore
import Foundation

public enum SystemIdentity {
    public static let since = "0.7.2"
    public static let moveCheckLine = "migrate-identity: 1"

    public enum Installed: Equatable, Sendable {
        case none
        case this
        case movable(version: String?)
        case tooOld(version: String?)
    }

    public static func installed(info: [String: Any]?, check: () -> String?) -> Installed {
        guard let info else { return .none }
        guard info["CFBundleIdentifier"] as? String != Updater.bundleID else { return .this }
        let version = info["CFBundleShortVersionString"] as? String
        let answered = check()?.split(whereSeparator: \.isNewline).contains { $0 == moveCheckLine } == true
        return answered ? .movable(version: version) : .tooOld(version: version)
    }

    public static func moved(_ result: UpdateResult) -> Bool {
        result.ok && result.from.range(of: #"^[0-9]+(\.[0-9]+)*$"#, options: .regularExpression) != nil
            && SemVer.compare(result.from, since) < 0 && SemVer.compare(result.to, since) >= 0
    }

    public enum FirstShown: Equatable, Sendable {
        case nothing
        case inputSourceStep
        case permissions
    }

    public static func firstShown(after result: UpdateResult?, inputSourceEnabled: Bool) -> FirstShown {
        guard let result, moved(result) else { return .nothing }
        return inputSourceEnabled ? .permissions : .inputSourceStep
    }
}
