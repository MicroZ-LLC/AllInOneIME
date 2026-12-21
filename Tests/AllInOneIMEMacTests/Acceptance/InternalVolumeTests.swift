@testable import AllInOneIMEMac
import Foundation
import Testing

struct InternalVolumeTests {
    static let translocated = "/private/var/folders/x/AppTranslocation/ID"

    static func mounts(_ extra: [(path: String, isLocal: Bool)], sources: [String: String] = [:]) -> Mounts {
        Mounts(points: [(path: "/", isLocal: true)] + extra, sources: sources.merging(["/": "/dev/disk3s1s1"]) { first, _ in first })
    }

    @Test func theRootAndTheSystemVolumesAreInternal() {
        let mounts = Self.mounts([(path: "/System/Volumes/Data", isLocal: true)],
                                 sources: ["/System/Volumes/Data": "/dev/disk3s5"])
        #expect(mounts.isInternal("/Applications/App.app"))
        #expect(mounts.isInternal("/System/Volumes/Data/Applications/App.app"))
    }

    @Test func aNetworkMountIsNotInternal() {
        let mounts = Self.mounts([(path: "/Volumes/server", isLocal: false)], sources: ["/Volumes/server": "//user@host/share"])
        #expect(!mounts.isInternal("/Volumes/server"))
        #expect(!mounts.isInternal("/Volumes/server/App.app"))
    }

    @Test(arguments: [("/Volumes/server/App.app", false), ("/Applications/App.app", true)])
    func aTranslocatedAppGoesByItsSource(_ source: String, _ isInternal: Bool) {
        let mounts = Self.mounts([(path: Self.translocated, isLocal: true), (path: "/Volumes/server", isLocal: false)],
                                 sources: [Self.translocated: source])
        #expect(mounts.isInternal(Self.translocated + "/d/App.app") == isInternal)
    }

    @Test func sourcesPointingAtEachOtherEndAndAreNotInternal() {
        let mounts = Self.mounts([(path: "/private/a", isLocal: true), (path: "/private/b", isLocal: true)],
                                 sources: ["/private/a": "/private/b/App.app", "/private/b": "/private/a/App.app"])
        #expect(!mounts.isInternal("/private/a/App.app"))
        #expect(!mounts.isInternal("/private/b/App.app"))
    }

    @Test func theLongestMountPointWinsWhateverTheCase() {
        let mounts = Self.mounts([(path: "/Volumes", isLocal: true), (path: "/Volumes/Server", isLocal: false)],
                                 sources: ["/Volumes": "/Applications"])
        #expect(!mounts.isInternal("/volumes/SERVER/App.app"))
        #expect(mounts.isInternal("/VOLUMES/other/App.app"))
    }

    @Test func aLocalMountWhoseFolderDoesNotExistIsNotInternal() {
        let point = "/Volumes/no-such-disk-\(UUID().uuidString)"
        let mounts = Self.mounts([(path: point, isLocal: true)], sources: [point: "/dev/disk99s1"])
        #expect(!mounts.isInternal(point + "/App.app"))
    }

    @Test func thisMacsApplicationsAndTemporaryFolderAreInternal() {
        let mounts = Mounts()
        #expect(mounts.isInternal("/Applications"))
        #expect(mounts.isInternal(FileManager.default.temporaryDirectory.path))
    }
}
