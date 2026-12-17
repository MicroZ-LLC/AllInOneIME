import Foundation

/// The core's package folder (MicroZ-LLC/AllInOneIME-Core), where the tests read its files: its sources, its String
/// Catalog, its host scenarios. The root package depends on it by URL, so it is SwiftPM's checkout of it, not a folder
/// of this repository: `$ALLINONEIME_CORE_DIR` when it is set and not empty (`make test-mac` exports it, from
/// Scripts/core-dir.sh, which knows a `swift package edit` override too), else `<repository>/.build/checkouts/
/// AllInOneIME-Core`. A test that needs it fails when it isn't there (`require()`), never skips.
enum CoreCheckout {
    /// The environment variable that names the core's folder.
    static let variable = "ALLINONEIME_CORE_DIR"

    /// The repository root (this file is Tests/AllInOneIMEMacTests/CoreCheckout.swift).
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    /// Where SwiftPM checks the core out when nothing else is named.
    static let checkout = repository.appendingPathComponent(".build/checkouts/AllInOneIME-Core", isDirectory: true)

    /// The value of `ALLINONEIME_CORE_DIR`, when it is set and not empty.
    static var given: String? {
        ProcessInfo.processInfo.environment[variable].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The core's package folder.
    static var root: URL { given.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? checkout }

    static var sources: URL { root.appendingPathComponent("Sources", isDirectory: true) }
    static var resources: URL { root.appendingPathComponent("Resources", isDirectory: true) }
    static var tests: URL { root.appendingPathComponent("Tests", isDirectory: true) }
    /// The core's String Catalog (its interface text).
    static var catalog: URL { resources.appendingPathComponent("Localizable.xcstrings") }

    /// `relative` (a path such as "Sources/AllInOneIMECore/WeekStats.swift") below the core's folder.
    static func url(_ relative: String) -> URL { root.appendingPathComponent(relative) }

    /// The core's folder, after checking that it is there (a folder with the core's Package.swift).
    @discardableResult
    static func require() throws -> URL {
        let package = root.appendingPathComponent("Package.swift")
        guard FileManager.default.fileExists(atPath: package.path) else { throw Missing() }
        return root
    }

    /// `relative` below the core's folder, after checking that the folder is there.
    static func file(_ relative: String) throws -> URL { try require().appendingPathComponent(relative) }

    /// The text of `relative` below the core's folder.
    static func text(_ relative: String) throws -> String {
        try String(contentsOf: file(relative), encoding: .utf8)
    }

    /// The core's folder isn't there: says where it looked, and what to do.
    struct Missing: Error, CustomStringConvertible {
        var description: String {
            let named = CoreCheckout.given.map { "\(CoreCheckout.variable)=\($0) (set: used)" }
                ?? "\(CoreCheckout.variable) (not set)"
            return "the core's checkout (a folder with the core's Package.swift) isn't there. Looked at \(named), and "
                + "\(CoreCheckout.checkout.path) (used when \(CoreCheckout.variable) is not set). Run `swift package "
                + "resolve` in \(CoreCheckout.repository.path), or set \(CoreCheckout.variable) to the core's folder "
                + "(`make test-mac` sets it from Scripts/core-dir.sh)."
        }
    }
}
