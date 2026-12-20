import Foundation
import Security

public enum CodeSignature {
    public struct Failure: Error, Equatable {
        public var app: String
        public var status: OSStatus
    }

    public static let ownTeamID: String? = {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }()

    public static func check(_ app: URL, identifier: String, team: String?) throws {
        var text = "identifier \"\(identifier)\""
        if let team {
            text += " and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
        }
        var requirement: SecRequirement?
        var code: SecStaticCode?
        var status = SecRequirementCreateWithString(text as CFString, [], &requirement)
        if status == errSecSuccess { status = SecStaticCodeCreateWithPath(app as CFURL, [], &code) }
        if status == errSecSuccess, let code {
            let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate))
            status = SecStaticCodeCheckValidity(code, flags, requirement)
        }
        guard status == errSecSuccess else { throw Failure(app: app.lastPathComponent, status: status) }
    }

    public static func removeQuarantine(_ app: URL) {
        removexattr(app.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        let items = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)
        while let item = items?.nextObject() as? URL {
            removexattr(item.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
    }
}

public struct BundleSwap: Sendable {
    public struct Move: Equatable, Sendable {
        public var from: URL
        public var to: URL
    }

    public enum Failure: Error, LocalizedError, Equatable {
        case notRestored(String, folder: String)

        public var errorDescription: String? {
            switch self {
            case let .notRestored(reason, folder):
                return "\(reason); the previous apps couldn't be put back and are in \(folder)"
            }
        }
    }

    public let aside: URL
    public private(set) var movedAside: [Move] = []
    public private(set) var placed: [URL] = []

    public static func exists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }

    public static func perform(placing items: [(new: URL, destination: URL)], replacing: [URL], aside: URL) throws -> BundleSwap {
        let manager = FileManager.default
        try manager.createDirectory(at: aside, withIntermediateDirectories: true)
        var swap = BundleSwap(aside: aside)
        do {
            for (index, app) in replacing.enumerated() where exists(app) {
                let parked = aside.appendingPathComponent("\(index)-\(app.lastPathComponent)")
                try manager.moveItem(at: app, to: parked)
                swap.movedAside.append(Move(from: app, to: parked))
            }
            for item in items {
                try manager.createDirectory(at: item.destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try manager.moveItem(at: item.new, to: item.destination)
                swap.placed.append(item.destination)
            }
        } catch {
            try swap.rollBack(reason: error.localizedDescription)
            throw error
        }
        return swap
    }

    private init(aside: URL) { self.aside = aside }

    public func rollBack(reason: String) throws {
        let manager = FileManager.default
        for app in placed { try? manager.removeItem(at: app) }
        var restored = true
        for item in movedAside.reversed() where (try? manager.moveItem(at: item.to, to: item.from)) == nil {
            restored = false
        }
        guard restored else { throw Failure.notRestored(reason, folder: aside.path) }
    }

    public func commit() {
        try? FileManager.default.removeItem(at: aside)
    }
}
