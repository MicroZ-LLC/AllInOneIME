@testable import AllInOneIMEMac
import Foundation
import Testing

struct InternalVolumeTests {
    static let translocated = "/private/var/folders/x/AppTranslocation/ID"

    static let internalImage = "/Users/x/Downloads/Lark.dmg"

    static func mounts(_ extra: [(path: String, isLocal: Bool)], sources: [String: String] = [:],
                       images: [String: String] = [:]) -> Mounts {
        Mounts(points: [(path: "/", isLocal: true)] + extra, sources: sources.merging(["/": "/dev/disk3s1s1"]) { first, _ in first },
               images: images)
    }

    static func larkImage(_ file: String?) -> Mounts {
        mounts([(path: "/Volumes/Lark", isLocal: true), (path: translocated, isLocal: true),
                (path: "/Volumes/server", isLocal: false), (path: "/Volumes/no-such-stick", isLocal: true)],
               sources: ["/Volumes/Lark": "/dev/disk6s2", translocated: "/Volumes/Lark/LarkSuite.app",
                         "/Volumes/server": "//user@host/share", "/Volumes/no-such-stick": "/dev/disk99s1"],
               images: file.map { ["/dev/disk6s2": $0] } ?? [:])
    }

    static func expectLark(_ mounts: Mounts, isInternal: Bool) {
        #expect(mounts.isInternal("/Volumes/Lark/LarkSuite.app") == isInternal, "on the disk image itself")
        #expect(mounts.isInternal(translocated + "/d/LarkSuite.app") == isInternal, "through the translocation mount")
    }

    static func nested(outer file: String) -> Mounts {
        mounts([(path: "/Volumes/Outer", isLocal: true), (path: "/Volumes/Inner", isLocal: true),
                (path: "/Volumes/server", isLocal: false), (path: translocated, isLocal: true)],
               sources: ["/Volumes/Outer": "/dev/disk7s1", "/Volumes/Inner": "/dev/disk8s1",
                         "/Volumes/server": "//user@host/share", translocated: "/Volumes/Inner/App.app"],
               images: ["/dev/disk7s1": file, "/dev/disk8s1": "/Volumes/Outer/Inner.dmg"])
    }

    @Test func anAppOnADiskImageWhoseFileIsOnTheInternalVolumeIsInternal() {
        Self.expectLark(Self.larkImage(Self.internalImage), isInternal: true)
    }

    @Test(arguments: ["/Volumes/server/Lark.dmg", "/Volumes/no-such-stick/Lark.dmg"])
    func anAppOnADiskImageWhoseFileIsOnAnExternalOrNetworkVolumeIsNotInternal(_ file: String) {
        Self.expectLark(Self.larkImage(file), isInternal: false)
    }

    @Test func anAppOnADiskImageWhoseFileIsNotKnownIsNotInternal() {
        Self.expectLark(Self.larkImage(nil), isInternal: false)
    }

    @Test(arguments: [(internalImage, true), ("/Volumes/server/Outer.dmg", false)])
    func aDiskImageInsideADiskImageGoesByTheOutermostFile(_ file: String, _ isInternal: Bool) {
        let mounts = Self.nested(outer: file)
        #expect(mounts.isInternal("/Volumes/Inner/App.app") == isInternal)
        #expect(mounts.isInternal(Self.translocated + "/d/App.app") == isInternal)
    }

    @Test func diskImagesThatLieInEachOtherEndAndAreNotInternal() {
        let mounts = Self.mounts([(path: "/Volumes/A", isLocal: true), (path: "/Volumes/B", isLocal: true)],
                                 sources: ["/Volumes/A": "/dev/disk7s1", "/Volumes/B": "/dev/disk8s1"],
                                 images: ["/dev/disk7s1": "/Volumes/B/A.dmg", "/dev/disk8s1": "/Volumes/A/B.dmg"])
        #expect(!mounts.isInternal("/Volumes/A/App.app"))
        #expect(!mounts.isInternal("/Volumes/B/App.app"))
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
