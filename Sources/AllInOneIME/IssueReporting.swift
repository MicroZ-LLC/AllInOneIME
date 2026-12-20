import AllInOneIMECore
import AppKit

@MainActor
enum IssueReporting {
    static func diagnostics(config: Config, plugins: Int, extensions: Int) -> IssueReport.Diagnostics {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let macOS = "\(version.majorVersion).\(version.minorVersion)" + (version.patchVersion > 0 ? ".\(version.patchVersion)" : "")
        let packs = LanguagePack.catalog.compactMap { pack -> String? in
            guard case let .installed(record) = LanguagePackManager.shared.state(pack) else { return nil }
            return "\(record.id) \(record.version)"
        }
        return IssueReport.Diagnostics(config: config, macOS: macOS, architecture: architecture,
                                       interfaceLanguage: config.uiLanguage ?? "system (\(UIText.language))",
                                       languagePacks: packs, plugins: plugins, extensions: extensions)
    }

    static func current(config: Config) -> IssueReport.Diagnostics {
        diagnostics(config: config, plugins: LivePlugins.current().count, extensions: LiveExtensions.current(config).commands.count)
    }

    static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        var translated: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let rosetta = sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0 && translated == 1
        return rosetta ? "x86_64 (Rosetta)" : "x86_64"
        #endif
    }
}
