import Foundation
import AllInOneIMECore

extension Platform {
    public static var mac: Platform {
        var platform = Platform()
        platform.processes = MacProcessLauncher()
        if let macKeys { platform.secrets = macKeys }
        return platform
    }

    private static let macKeys: SecretStore? = {
        guard let keys = KeySync.system else { return nil }
        let syncing =
            (try? Config.load()).map { $0.iCloudSync.syncsKeys }
            ?? KeySync.Marker.read(at: KeySync.Marker.url(besides: ICloudSync.State.defaultURL))?.syncing ?? false
        keys.start(syncing: syncing)
        return keys.store
    }()
}

public struct MacProcessLauncher: ProcessLauncher {
    private let base = FoundationProcessLauncher()
    private let developerFolders: @Sendable () -> [String]

    public init(developerFolders: @escaping @Sendable () -> [String] = { DeveloperTools.folders }) {
        self.developerFolders = developerFolders
    }

    public var canLaunch: Bool { true }
    public var environment: [String: String] { ShellEnvironment.current }
    public var loginEnvironment: [String: String] { ShellEnvironment.login }

    public func isRunnable(_ program: URL) -> Bool {
        !DeveloperTools.isStandIn(program) || DeveloperTools.installed(in: developerFolders())
    }

    public func launch(_ spec: LaunchSpec) throws -> any LaunchedProcess { try base.launch(spec) }
}
