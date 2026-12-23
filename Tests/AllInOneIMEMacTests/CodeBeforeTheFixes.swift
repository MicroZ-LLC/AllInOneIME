@testable import AllInOneIMEMac
import Foundation

protocol MountsBefore {}

extension MountsBefore where Self == Mounts {
    init(points: [(path: String, isLocal: Bool)], sources: [String: String], images: [String: String]) {
        self = Mounts(points: points)
    }

    func isInternal(_ path: String) -> Bool { true }
}

extension Mounts: MountsBefore {}

protocol WindowWalkBefore {}

extension WindowWalkBefore {
    var holdsNoText: Bool { false }
}

extension FrontWindowWalk: WindowWalkBefore {}

protocol KnownBefore {}

extension KnownBefore where Self == ChromiumApps.Known {
    init(now: @escaping () -> TimeInterval, listFrameworks: @escaping (URL) -> [String]?,
         helperPaths: @escaping (String) -> [String], locate: @escaping (String) -> URL?) {
        self.init(now: now, listFrameworks: listFrameworks, locate: locate)
    }
}

extension ChromiumApps.Known: KnownBefore {}
