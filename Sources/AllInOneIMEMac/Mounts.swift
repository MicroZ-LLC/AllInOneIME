import Darwin
import Foundation

public struct Mounts: Sendable {
    let points: [(path: String, isLocal: Bool)]

    public init() {
        var mounts: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&mounts, MNT_NOWAIT)
        defer { free(mounts) }
        let list = UnsafeBufferPointer(start: mounts, count: mounts == nil ? 0 : Int(max(count, 0)))
        self.init(points: list.map { mount in
            (withUnsafeBytes(of: mount.f_mntonname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) },
             mount.f_flags & UInt32(MNT_LOCAL) != 0)
        })
    }

    init(points: [(path: String, isLocal: Bool)]) {
        self.points = points.map { ($0.path.lowercased(), $0.isLocal) }
    }

    func isLocalVolume(_ path: String) -> Bool {
        let path = path.lowercased()
        var best = (length: -1, isLocal: true)
        for point in points where point.path.utf8.count > best.length
            && (point.path == "/" || path == point.path || path.hasPrefix(point.path + "/")) {
            best = (point.path.utf8.count, point.isLocal)
        }
        return best.isLocal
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
