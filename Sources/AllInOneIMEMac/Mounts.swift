import Darwin
import Foundation

public struct Mounts: Sendable {
    let points: [(path: String, isLocal: Bool)]
    private let origins: [String: (mountPoint: String, source: String)]

    public init() {
        var mounts: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&mounts, MNT_NOWAIT)
        defer { free(mounts) }
        let list = UnsafeBufferPointer(start: mounts, count: mounts == nil ? 0 : Int(max(count, 0)))
        func text<T>(_ field: T) -> String {
            withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        self.init(points: list.map { (text($0.f_mntonname), $0.f_flags & UInt32(MNT_LOCAL) != 0) },
                  sources: Dictionary(list.map { (text($0.f_mntonname), text($0.f_mntfromname)) }, uniquingKeysWith: { first, _ in first }))
    }

    init(points: [(path: String, isLocal: Bool)], sources: [String: String] = [:]) {
        self.points = points.map { ($0.path.lowercased(), $0.isLocal) }
        origins = Dictionary(points.map { ($0.path.lowercased(), ($0.path, sources[$0.path] ?? "")) },
                             uniquingKeysWith: { first, _ in first })
    }

    private func point(holding path: String) -> (path: String, isLocal: Bool)? {
        let path = path.lowercased()
        var best: (path: String, isLocal: Bool)?
        for point in points where point.path.utf8.count > best?.path.utf8.count ?? -1
            && (point.path == "/" || path == point.path || path.hasPrefix(point.path + "/")) {
            best = point
        }
        return best
    }

    func isLocalVolume(_ path: String) -> Bool {
        point(holding: path)?.isLocal ?? true
    }

    public func isInternal(_ path: String) -> Bool {
        isInternal(path, sourcesLeft: 4)
    }

    private func isInternal(_ path: String, sourcesLeft: Int) -> Bool {
        guard let point = point(holding: path), point.isLocal, let origin = origins[point.path] else { return false }
        if point.path == "/" || point.path.hasPrefix("/system/volumes/") { return true }
        if origin.source.hasPrefix("/"), !origin.source.hasPrefix("/dev/") {
            return sourcesLeft > 0 && isInternal(origin.source, sourcesLeft: sourcesLeft - 1)
        }
        let keys: Set<URLResourceKey> = [.volumeIsInternalKey, .volumeIsRemovableKey]
        let values = try? URL(fileURLWithPath: origin.mountPoint).resourceValues(forKeys: keys)
        return values?.volumeIsInternal == true && values?.volumeIsRemovable != true
    }

    public func isLocal(_ path: String) -> Bool {
        var resolved = ""
        var rest = path.split(separator: "/").reversed().map(String.init)
        var links = 0
        while let part = rest.popLast() {
            if part == "." { continue }
            if part == ".." {
                resolved = resolved.lastIndex(of: "/").map { String(resolved[..<$0]) } ?? ""
                continue
            }
            let next = resolved + "/" + part
            guard isLocalVolume(next) else { return false }
            var info = stat()
            guard lstat(next, &info) == 0 else { return true }
            guard info.st_flags & UInt32(SF_DATALESS) == 0 else { return false }
            guard info.st_mode & S_IFMT == S_IFLNK else {
                resolved = next
                continue
            }
            links += 1
            guard links <= MAXSYMLINKS, let target = try? FileManager.default.destinationOfSymbolicLink(atPath: next) else { return false }
            if target.hasPrefix("/") { resolved = "" }
            rest += target.split(separator: "/").reversed().map(String.init)
        }
        return isLocalVolume(resolved.isEmpty ? "/" : resolved)
    }
}
