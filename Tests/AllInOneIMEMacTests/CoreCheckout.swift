import Foundation

enum CoreCheckout {
    static let variable = "ALLINONEIME_CORE_DIR"

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    static let checkout = repository.appendingPathComponent(".build/checkouts/AllInOneIME-Core", isDirectory: true)

    static var given: String? {
        ProcessInfo.processInfo.environment[variable].flatMap { $0.isEmpty ? nil : $0 }
    }

    static var root: URL { given.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? checkout }

    static var sources: URL { root.appendingPathComponent("Sources", isDirectory: true) }
    static var resources: URL { root.appendingPathComponent("Resources", isDirectory: true) }
    static var tests: URL { root.appendingPathComponent("Tests", isDirectory: true) }
    static var catalog: URL { resources.appendingPathComponent("Localizable.xcstrings") }

    static func url(_ relative: String) -> URL { root.appendingPathComponent(relative) }

    @discardableResult
    static func require() throws -> URL {
        let package = root.appendingPathComponent("Package.swift")
        guard FileManager.default.fileExists(atPath: package.path) else { throw Missing() }
        return root
    }

    static func file(_ relative: String) throws -> URL { try require().appendingPathComponent(relative) }

    static func text(_ relative: String) throws -> String {
        try String(contentsOf: file(relative), encoding: .utf8)
    }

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
