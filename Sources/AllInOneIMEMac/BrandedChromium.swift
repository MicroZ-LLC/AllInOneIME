import Foundation

public final class BrandedChromium: @unchecked Sendable {
    private static let probeWait: TimeInterval = 1
    private static let suffix = " Framework.framework"

    private enum Kind {
        case native, branded, unprobed(bundle: URL, names: [String])

        var isChromium: Bool {
            if case .native = self { return false }
            return true
        }

        var isBranded: Bool {
            if case .branded = self { return true }
            return false
        }

        var isUnprobed: Bool {
            if case .unprobed = self { return true }
            return false
        }
    }

    private let lock = NSLock()
    private var kinds: [String: Kind] = [:]
    private var unlisted: [String: TimeInterval] = [:]
    private var probing: Set<String> = []
    private let retry: TimeInterval
    private let now: () -> TimeInterval

    init(retry: TimeInterval, now: @escaping () -> TimeInterval) { (self.retry, self.now) = (retry, now) }

    func isChromium(_ bundleID: String) -> Bool? {
        guard let kind = lock.withLock({ kinds[bundleID] }) else { return failedLately(bundleID) ? false : nil }
        return settled(bundleID, kind).isChromium
    }

    func isChromium(_ bundleID: String, in bundle: URL, listed names: [String]?, at time: TimeInterval) -> Bool {
        guard let names else {
            fail(bundleID, at: time)
            return isChromium(bundleID) ?? false
        }
        let kind = lock.withLock { () -> Kind in
            unlisted[bundleID] = nil
            if let known = kinds[bundleID] { return known }
            let found = Self.mayBeBranded(names) ? Kind.unprobed(bundle: bundle, names: names) : .native
            kinds[bundleID] = found
            return found
        }
        return settled(bundleID, kind).isChromium
    }

    func fail(_ bundleID: String, at time: TimeInterval) {
        lock.withLock { if kinds[bundleID] == nil { unlisted[bundleID] = time } }
    }

    fileprivate func isBranded(_ bundleID: String) -> Bool { lock.withLock { kinds[bundleID]?.isBranded == true } }

    fileprivate func isUnsettled(_ bundleID: String) -> Bool {
        lock.withLock { kinds[bundleID]?.isUnprobed == true || unlisted[bundleID] != nil }
    }

    fileprivate func failedLately(_ bundleID: String) -> Bool {
        let time = now()
        return lock.withLock { unlisted[bundleID].map { time - $0 < retry } == true }
    }

    private func settled(_ bundleID: String, _ kind: Kind) -> Kind {
        guard case let .unprobed(bundle, names) = kind else { return kind }
        guard Thread.isMainThread else {
            return claim(bundleID) ? probed(bundleID, bundle, names) : afterProbe(bundleID, kind)
        }
        if claim(bundleID) { DispatchQueue.global(qos: .userInitiated).async { [self] in _ = probed(bundleID, bundle, names) } }
        return kind
    }

    private func afterProbe(_ bundleID: String, _ kind: Kind) -> Kind {
        let limit = ProcessInfo.processInfo.systemUptime + Self.probeWait
        while lock.withLock({ probing.contains(bundleID) }) {
            guard ProcessInfo.processInfo.systemUptime < limit else { return kind }
            // swiftlint:disable:next blocking_call - never the main thread: the caller checked
            Thread.sleep(forTimeInterval: 0.005)
        }
        return lock.withLock { kinds[bundleID] } ?? kind
    }

    private func claim(_ bundleID: String) -> Bool {
        guard !failedLately(bundleID) else { return false }
        return lock.withLock { kinds[bundleID]?.isUnprobed == true && probing.insert(bundleID).inserted }
    }

    private func probed(_ bundleID: String, _ bundle: URL, _ names: [String]) -> Kind {
        let branded = Self.isBranded(bundle: bundle, frameworks: names)
        let time = now()
        return lock.withLock {
            probing.remove(bundleID)
            guard let branded else {
                unlisted[bundleID] = time
                return .unprobed(bundle: bundle, names: names)
            }
            let found: Kind = branded ? .branded : .native
            (kinds[bundleID], unlisted[bundleID]) = (found, nil)
            return found
        }
    }
}

extension BrandedChromium {
    private enum Found { case folder, other, nothing, unknown }

    private static func look(_ path: String) -> Found {
        var info = stat()
        if stat(path, &info) == 0 { return info.st_mode & S_IFMT == S_IFDIR ? .folder : .other }
        return errno == ENOENT ? .nothing : .unknown
    }

    public static func frameworkNames(in bundle: URL) -> [String]? {
        let path = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).path
        switch look(path) {
        case .folder: return try? FileManager.default.contentsOfDirectory(atPath: path)
        case .other, .nothing: return []
        case .unknown: return nil
        }
    }

    static func mayBeBranded(_ names: [String]) -> Bool { names.contains { $0.hasSuffix(suffix) && $0.count > suffix.count } }

    static func isBranded(bundle: URL, frameworks names: [String]) -> Bool? {
        let directory = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        let answers = names.lazy.filter { mayBeBranded([$0]) }.map { name in
            hasHelper(
                "\(name.dropLast(suffix.count)) Helper.app",
                versions: directory.appendingPathComponent(name).appendingPathComponent("Versions", isDirectory: true))
        }
        return either(answers)
    }

    private static func hasHelper(_ helper: String, versions: URL) -> Bool? {
        switch look(versions.path) {
        case .nothing: return false
        case .unknown: return nil
        case .folder, .other: break
        }
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: versions.path) else { return nil }
        return either(
            entries.lazy.filter(ChromiumApps.isChromiumVersion).map { entry in
                switch look(versions.appendingPathComponent("\(entry)/Helpers/\(helper)").path) {
                case .folder, .other: return true
                case .nothing: return false
                case .unknown: return nil
                }
            })
    }

    private static func either(_ answers: some Sequence<Bool?>) -> Bool? {
        var sure = true
        for answer in answers {
            if answer == true { return true }
            if answer == nil { sure = false }
        }
        return sure ? false : nil
    }
}

extension ChromiumApps.Known {
    public func isBrandedChromium(_ bundleID: String?) -> Bool { unnamed(bundleID).map(branded.isBranded) ?? false }

    public func isUnsettled(_ bundleID: String?) -> Bool { unnamed(bundleID).map(branded.isUnsettled) ?? false }

    public func listingFailed(_ bundleID: String?) -> Bool { unnamed(bundleID).map(branded.failedLately) ?? false }

    public func warm(_ bundleID: String?) {
        guard let bundleID, !bundleID.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { [self] in _ = isChromium(bundleID) }
    }
}
