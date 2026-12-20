import AllInOneIMECore
import ApplicationServices
import Foundation
import UniformTypeIdentifiers

public enum FrontWindowNodes {
    public static let visibleText = "visibleText"
    public static let frame = "frame"
    public static let skippedRoles: Set<String> = [
        kAXMenuBarRole, kAXMenuRole, kAXMenuItemRole, kAXToolbarRole, kAXScrollBarRole, kAXButtonRole, kAXCheckBoxRole,
        kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole, kAXImageRole, kAXSliderRole, kAXIncrementorRole,
        kAXValueIndicatorRole, kAXDisclosureTriangleRole, kAXSplitterRole, kAXGrowAreaRole,
    ]
    public static let textRoles: Set<String> = [kAXStaticTextRole, "AXHeading"]

    public static func isPassword(_ attributes: [String: Any]) -> Bool {
        attributes[kAXRoleAttribute] as? String == "AXSecureTextField"
            || attributes[kAXSubroleAttribute] as? String == kAXSecureTextFieldSubrole
    }

    public static func isPassword(role: (read: AXError, value: CFTypeRef?), subrole: (read: AXError, value: CFTypeRef?)) -> Bool? {
        func told(_ read: AXError, _ value: CFTypeRef?, _ secure: String) -> Bool? {
            switch read {
            case .success: return value as? String == secure
            case .noValue, .attributeUnsupported: return false
            default: return nil
            }
        }
        let answers = [told(role.read, role.value, "AXSecureTextField"), told(subrole.read, subrole.value, kAXSecureTextFieldSubrole)]
        if answers.contains(true) { return true }
        return answers.contains(nil) ? nil : false
    }

    public static func isFocusedField(role: String?, subrole: String?, editable: Bool) -> Bool {
        guard let role, role != "AXWebArea" else { return false }
        let password = role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole
        return PageNode.fieldRoles.contains(role) || password || editable
    }

    public static func node(_ attributes: [String: Any]) -> PageNode {
        func text(_ name: String) -> String? {
            guard let text = (attributes[name] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
            else { return nil }
            return text
        }
        let role = text(kAXRoleAttribute) ?? ""
        let secure = isPassword(attributes)
        var node = PageNode(role: role, subrole: secure ? kAXSecureTextFieldSubrole : text(kAXSubroleAttribute),
                            frame: attributes[frame] as? CGRect)
        guard !secure else { return node }
        if node.isField {
            node.value = text(visibleText) ?? text(kAXValueAttribute)
        } else if textRoles.contains(role) {
            node.value = text(kAXValueAttribute) ?? text(kAXTitleAttribute) ?? text(kAXDescriptionAttribute)
        }
        return node
    }

    public static func goesInto(_ node: PageNode) -> Bool {
        !node.role.isEmpty && !node.isPassword && !node.isField && !skippedRoles.contains(node.role) && node.value == nil
    }

    public static func window(_ root: PageNode, title: String?, viewport: CGRect?) -> FrontContext.Source {
        var content = root
        content.children = root.children.filter { !isTitleBarText($0, title: title, window: viewport) && !isBar($0) }
        return .window(title: title, lines: FrontContext.windowLines(content, viewport: viewport))
    }

    static let titleBarHeight: CGFloat = 28

    static func isTitleBarText(_ node: PageNode, title: String?, window: CGRect?) -> Bool {
        guard node.role == kAXStaticTextRole else { return false }
        if let title, node.value == title.trimmingCharacters(in: .whitespacesAndNewlines) { return true }
        guard let window, let frame = node.frame else { return false }
        return frame.minY >= window.minY && frame.maxY <= window.minY + titleBarHeight
    }

    static let controlRoles: Set<String> = [
        kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole, kAXComboBoxRole,
        kAXSliderRole, kAXIncrementorRole, kAXDisclosureTriangleRole, kAXColorWellRole,
    ]

    static func isBar(_ node: PageNode) -> Bool {
        guard [kAXGroupRole, kAXRadioGroupRole].contains(node.role), node.children.count >= 2 else { return false }
        return node.children.filter(isControl).count * 2 > node.children.count
    }

    private static func isControl(_ node: PageNode) -> Bool {
        controlRoles.contains(node.role)
            || [kAXGroupRole, kAXRadioGroupRole].contains(node.role) && !node.children.isEmpty && node.children.allSatisfy(isControl)
    }

    public static func pageTitle(web: String?, window: String?) -> String {
        [web, window].lazy.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }

    public static func mounts() -> [(path: String, local: Bool)] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let table = Array<statfs>(unsafeUninitializedCapacity: Int(count)) { buffer, filled in
            filled = Int(max(getfsstat(buffer.baseAddress, Int32(buffer.count * MemoryLayout<statfs>.stride), MNT_NOWAIT), 0))
        }
        return table.map { volume in
            var name = volume.f_mntonname
            let path = withUnsafeBytes(of: &name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return (path, volume.f_flags & UInt32(MNT_LOCAL) != 0)
        }
    }

    public static func isLocal(_ path: String, mounts: [(path: String, local: Bool)]) -> Bool {
        let volume = mounts.filter { path == $0.path || path.hasPrefix($0.path.hasSuffix("/") ? $0.path : $0.path + "/") }
            .max { $0.path.count < $1.path.count }
        return volume?.local == true
    }

    public static func plainText(_ url: URL, limit: Int) -> String? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .ubiquitousItemDownloadingStatusKey]
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .text),
              let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
              values.ubiquitousItemDownloadingStatus.map({ $0 == .current }) ?? true,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: limit * 4) else { return nil }
        var text = String(decoding: data, as: UTF8.self)
        while text.hasSuffix("\u{FFFD}") { text.removeLast() }
        guard !text.contains("\u{FFFD}") else { return nil }
        return String(text.prefix(limit))
    }
}
