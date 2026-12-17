import AllInOneIMECore
import ApplicationServices
import Foundation
import UniformTypeIdentifiers

/// What the reader of the window in front keeps of what Accessibility tells (the input method's `FrontWindowReader` and
/// `FrontContextReader`, which walk the elements off the main thread): an element as a `PageNode` (`node(_:)`), whether
/// the walk goes into it (`goesInto`), and a selected plain-text file's first characters (`plainText`). Never a password
/// field's value, nor anything in one.
public enum FrontWindowNodes {
    /// The key under which the walk passes a field's visible text (`kAXVisibleCharacterRangeAttribute`'s string) to `node`.
    public static let visibleText = "visibleText"
    /// The key under which the walk passes an element's frame (`CGRect`, top-left origin) to `node`.
    public static let frame = "frame"
    /// Never read into: the app's bars and menus, and controls, whose words are the app's, not the window's content.
    public static let skippedRoles: Set<String> = [
        kAXMenuBarRole, kAXMenuRole, kAXMenuItemRole, kAXToolbarRole, kAXScrollBarRole, kAXButtonRole, kAXCheckBoxRole,
        kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole, kAXImageRole, kAXSliderRole, kAXIncrementorRole,
        kAXValueIndicatorRole, kAXDisclosureTriangleRole, kAXSplitterRole, kAXGrowAreaRole,
    ]
    /// Whose words are their value (else their title, else their description).
    public static let textRoles: Set<String> = [kAXStaticTextRole, "AXHeading"]

    /// Whether `attributes` (by name, as Accessibility gives them) are a password field's: its subrole, or a role of its
    /// own.
    public static func isPassword(_ attributes: [String: Any]) -> Bool {
        attributes[kAXRoleAttribute] as? String == "AXSecureTextField"
            || attributes[kAXSubroleAttribute] as? String == kAXSecureTextFieldSubrole
    }

    /// Whether the focused element is a password field, by how the reads of its role and its subrole went, each by
    /// `FocusedField.isSecure(in:)`'s rule, as `isPassword(_:)` takes either (0.7.7, revision 6): read, by what it says
    /// (`AXSecureTextField`); none (`.noValue`, `.attributeUnsupported`), no; any other answer (none in time, the element
    /// gone), it can't be told. Either one a password field's: true; else either one not told: nil, and the reader reads
    /// nothing then; else false.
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

    /// Whether the focused element of a Chromium page whose tree is being woken is the field itself, of `role` and
    /// `subrole`: a field's role (`PageNode.fieldRoles`), a password field's (its password check then refuses it), or a
    /// content-editable editor of any other role (an `AXGroup`) that tells it is edited (`editable`: an editable
    /// ancestor, a value that can be set, a selected text range). Never the page itself: a web area tells a selected
    /// text range.
    public static func isFocusedField(role: String?, subrole: String?, editable: Bool) -> Bool {
        guard let role, role != "AXWebArea" else { return false }
        let password = role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole
        return PageNode.fieldRoles.contains(role) || password || editable
    }

    /// What of an element is kept, from its attributes (by name; `visibleText` and `frame` as the walk adds them): its
    /// role, subrole and frame; a field's visible text (else its value); a static text's value (else its title, else its
    /// description). A password field keeps nothing: no value, and the walk doesn't go into it (`goesInto`).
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

    /// Whether the walk reads what is in `node`: not a password field's, not a field's (its text is its value), not what
    /// `skippedRoles` names, not a text whose words were read.
    public static func goesInto(_ node: PageNode) -> Bool {
        !node.role.isEmpty && !node.isPassword && !node.isField && !skippedRoles.contains(node.role) && node.value == nil
    }

    /// The window's text, as read into `root` (the window's node, `FrontWindowWalk`): its `title`, once, and its
    /// content's lines (`FrontContext.windowLines`, only what is inside `viewport`), what the chip counts. Not the title
    /// bar's copy of the title (the window's own static text that is `title`, or sits in its title bar), nor a bar among
    /// the window's own elements (`isBar`: a format bar, its font size); a group of controls inside the content (a
    /// to-do's row, a message's reactions) is content: 0.7.7, revision 7.
    public static func window(_ root: PageNode, title: String?, viewport: CGRect?) -> FrontContext.Source {
        var content = root
        content.children = root.children.filter { !isTitleBarText($0, title: title, window: viewport) && !isBar($0) }
        return .window(title: title, lines: FrontContext.windowLines(content, viewport: viewport))
    }

    /// The height of a window's title bar, from its top.
    static let titleBarHeight: CGFloat = 28

    /// Whether `node`, one of a window's own elements, is its title bar's text: a static text that says the window's
    /// `title`, or sits in its title bar.
    static func isTitleBarText(_ node: PageNode, title: String?, window: CGRect?) -> Bool {
        guard node.role == kAXStaticTextRole else { return false }
        if let title, node.value == title.trimmingCharacters(in: .whitespacesAndNewlines) { return true }
        guard let window, let frame = node.frame else { return false }
        return frame.minY >= window.minY && frame.maxY <= window.minY + titleBarHeight
    }

    /// What a bar holds (a toolbar's, a format bar's): buttons, check boxes, pop-ups, a combo box (a font size)...
    static let controlRoles: Set<String> = [
        kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole, kAXComboBoxRole,
        kAXSliderRole, kAXIncrementorRole, kAXDisclosureTriangleRole, kAXColorWellRole,
    ]

    /// Whether `node`, one of a window's own elements, is a bar outside a toolbar (TextEdit's format bar: a group): a
    /// group more than half of whose elements are controls (`controlRoles`, or groups of them: a segmented control).
    /// What is in it is the app's, and a field there (a font size, a search) no content.
    static func isBar(_ node: PageNode) -> Bool {
        guard [kAXGroupRole, kAXRadioGroupRole].contains(node.role), node.children.count >= 2 else { return false }
        return node.children.filter(isControl).count * 2 > node.children.count
    }

    private static func isControl(_ node: PageNode) -> Bool {
        controlRoles.contains(node.role)
            || [kAXGroupRole, kAXRadioGroupRole].contains(node.role) && !node.children.isEmpty && node.children.allSatisfy(isControl)
    }

    /// A page's name (`PageContext.title`), from the titles its web area and its window tell (Accessibility's AXTitle):
    /// the web area's, else the window's (Safari's web area tells none; the window in front's read only, not
    /// `@agent`'s); none: the chip names its address (0.7.7, revision 7).
    public static func pageTitle(web: String?, window: String?) -> String {
        [web, window].lazy.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }

    /// The volumes mounted (where, and whether on this Mac: `MNT_LOCAL`, what `.volumeIsLocalKey` tells), from the
    /// kernel's mount table as it has it (`MNT_NOWAIT`): no volume is asked, so a network volume that hangs holds nothing
    /// up, as asking a file on it would.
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

    /// Whether `path` is on a volume of this Mac, by `mounts`: the one mounted deepest above it. Unknown: no.
    public static func isLocal(_ path: String, mounts: [(path: String, local: Bool)]) -> Bool {
        let volume = mounts.filter { path == $0.path || path.hasPrefix($0.path.hasSuffix("/") ? $0.path : $0.path + "/") }
            .max { $0.path.count < $1.path.count }
        return volume?.local == true
    }

    /// A plain-text file's first characters, at most `limit`: read from its start, never whole (`limit` × 4 bytes at
    /// most); nil for any other kind of file, or one that isn't UTF-8. Only a regular file that is on this Mac: never a
    /// named pipe (whose open would wait for a writer), nor a file in iCloud not downloaded (or not current), which reading
    /// would download. It reads the disk: off the main thread.
    public static func plainText(_ url: URL, limit: Int) -> String? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .ubiquitousItemDownloadingStatusKey]
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .text),
              let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
              values.ubiquitousItemDownloadingStatus.map({ $0 == .current }) ?? true,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: limit * 4) else { return nil }
        // A character cut at the end of what was read is dropped; one that isn't UTF-8 elsewhere: not text.
        var text = String(decoding: data, as: UTF8.self)
        while text.hasSuffix("\u{FFFD}") { text.removeLast() }
        guard !text.contains("\u{FFFD}") else { return nil }
        return String(text.prefix(limit))
    }
}
