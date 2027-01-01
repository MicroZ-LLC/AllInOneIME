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

    static func steps(itemByItem: Bool = opensItemByItem) -> String? {
        guard itemByItem else { return nil }
        return tr("这版 macOS 要多点几下：点「允许」→ + →「最近请求」里的 AllInOneIME Input →「覆盖系统保护」→ 5 项都点「好」（往下滚还有）→「允许系统与App保护覆盖」→ 输入登录密码。红色警告是 macOS 对每个要这项权限的 App 说的同一段话。只想先打中文，点「继续」就行。",
                  "This macOS takes a few more clicks: Allow → + → AllInOneIME Input under Recently Requested → Override System Protections → OK on all 5 items (scroll down for the rest) → Allow System & App Protection Override → your login password. The red warning is the same one macOS shows for every app that asks for this. To type Chinese first, just click Continue.")
    }
}
