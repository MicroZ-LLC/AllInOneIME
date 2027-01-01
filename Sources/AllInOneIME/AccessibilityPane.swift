import AllInOneIMECore
import Foundation

enum AccessibilityPane {
    static let opensItemByItem: Bool = {
        if #available(macOS 27.3, *) { return true }
        return false
    }()

    static func renamed(itemByItem: Bool = opensItemByItem) -> String? {
        guard itemByItem else { return nil }
        return tr("从 macOS 27.3 起，它在 系统设置 → 隐私与安全 →「系统与App保护覆盖」。", "Since macOS 27.3, it's System Settings → Privacy & Security → System & App Protection Override.")
    }

    static func allowing(itemByItem: Bool = opensItemByItem) -> String? {
        guard itemByItem else { return nil }
        return tr("这版 macOS 要多点几下：点「允许」，再照着屏幕左边出现的步骤点。红色警告是 macOS 对每个要这项权限的 App 说的同一段话。只想先打中文，点「继续」就行。",
                  "This macOS takes a few more clicks: click Allow, then follow the steps that appear at the left of the screen. The red warning is the same one macOS shows for every app that asks for this. To type Chinese first, just click Continue.")
    }

    static var stepsTitle: String { tr("允许 AllInOneIME", "Allow AllInOneIME") }

    static func clicks(itemByItem: Bool = opensItemByItem) -> [String]? {
        guard itemByItem else { return nil }
        return [
            tr("点 +，选「最近请求」里的 AllInOneIME Input", "Click +, then AllInOneIME Input under Recently Requested"),
            tr("点「覆盖系统保护」", "Click Override System Protections"),
            tr("5 项都点「好」，往下滚还有", "Click OK on all 5 items; scroll down for the rest"),
            tr("点「允许系统与App保护覆盖」，再输入登录密码", "Click Allow System & App Protection Override, then type your login password"),
        ]
    }
}
