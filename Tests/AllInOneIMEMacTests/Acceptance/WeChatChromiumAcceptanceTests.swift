import AllInOneIMETestSupport
import AllInOneIMEMac
import Foundation
import Testing

struct WeChatChromiumAcceptanceTests {
    static let weChatFrameworks = [
        "andromeda.framework", "ConfSDKdyn.framework", "ilink2.framework", "libEGL.dylib", "libGLESv2.dylib",
        "libmmmojo.dylib", "libwxocr.dylib", "mmcronet.framework", "MultiMediaDyn.framework", "owl.framework",
        "ProtobufLite.framework", "wechat.dylib",
    ]

    static func bundle(_ name: String, _ frameworks: [String], in folder: URL) throws -> URL {
        let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        for framework in frameworks {
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/Frameworks/" + framework),
                                                    withIntermediateDirectories: true)
        }
        return app
    }

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("wechat-chromium-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func weChatsFrameworksAreToldAsAChromiumApp() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let weChat = try Self.bundle("WeChat", Self.weChatFrameworks, in: folder)
        #expect(ChromiumApps.hasChromium(bundle: weChat),
                "a bundle with WeChat's frameworks (\(Self.weChatFrameworks)) isn't told as a Chromium app")
        let known = ChromiumApps.Known(now: { 100 }) { $0 == "com.tencent.xinWeChat" ? weChat : nil }
        #expect(known.isChromium("com.tencent.xinWeChat"), "WeChat, by its bundle id, isn't told as a Chromium app")
    }

    @Test func aNativeBundleWithOnlyWeChatsOwnFrameworksIsNot() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let native = ["ProtobufLite.framework", "MultiMediaDyn.framework", "libwxocr.dylib", "wechat.dylib", "ilink2.framework"]
        #expect(!ChromiumApps.hasChromium(bundle: try Self.bundle("Native", native, in: folder)),
                "a bundle with only \(native) is told as a Chromium app")
    }
}
