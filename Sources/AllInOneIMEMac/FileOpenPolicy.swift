import AllInOneIMECore
import AppKit
import UniformTypeIdentifiers

public enum FileOpenPolicy {
    public enum Action: Equatable, Sendable {
        case open
        case reveal
    }

    static let runExtensions: Set<String> = [
        "command", "tool", "sh", "zsh", "bash", "pl", "py", "rb", "jar", "terminal", "term",
    ]

    static let runTypes: [UTType] = [.executable, .unixExecutable, .shellScript, .script]

    static let runnerApps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
        "com.github.wez.wezterm", "dev.warp.Warp-Stable", "co.zeit.hyper", "org.tabby",
        "com.apple.JavaLauncher", "org.python.PythonLauncher",
    ]

    static let permissionlessVolumes: Set<String> = ["msdos", "exfat", "ntfs", "smbfs", "afpfs", "webdav"]

    public static func honoursExecuteBit(_ url: URL) -> Bool {
        honoursExecuteBit(volumeType: (try? url.resourceValues(forKeys: [.volumeTypeNameKey]))?.volumeTypeName)
    }

    static func honoursExecuteBit(volumeType: String?) -> Bool {
        volumeType.map { !permissionlessVolumes.contains($0.lowercased()) } ?? true
    }

    public static func openingAppID(_ url: URL) -> String? {
        NSWorkspace.shared.urlForApplication(toOpen: url).flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    public static func action(
        for url: URL, readsMetadata: Bool = true,
        volumeHonoursExecuteBit: (URL) -> Bool = FileOpenPolicy.honoursExecuteBit,
        openingAppID: (URL) -> String? = FileOpenPolicy.openingAppID
    ) -> Action {
        guard readsMetadata else { return runExtensions.contains(url.pathExtension.lowercased()) ? .reveal : .open }
        let linked = url.resolvingSymlinksInPath()
        let alias = (try? linked.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true
        let target = alias ? try? URL(resolvingAliasFileAt: linked, options: [.withoutUI, .withoutMounting]) : nil
        if alias && target == nil { return .reveal }
        let resolved = target?.resolvingSymlinksInPath() ?? linked
        let attributes = try? FileManager.default.attributesOfItem(atPath: resolved.path)
        if attributes?[.type] as? FileAttributeType == .typeDirectory { return .open }
        if runExtensions.contains(url.pathExtension.lowercased()) || runExtensions.contains(resolved.pathExtension.lowercased()) {
            return .reveal
        }
        guard attributes?[.type] as? FileAttributeType == .typeRegular else { return .open }
        let permissions = (attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        if permissions & 0o111 != 0, volumeHonoursExecuteBit(resolved) { return .reveal }
        return runsWhenOpened(resolved, openingAppID: openingAppID) ? .reveal : .open
    }

    static func runsWhenOpened(_ url: URL, openingAppID: (URL) -> String?) -> Bool {
        guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType else { return true }
        if runTypes.contains(where: { type.conforms(to: $0) }) { return true }
        return openingAppID(url).map { runnerApps.contains($0) } ?? false
    }

    public static func label(for url: URL) -> String {
        let result = SearchResult(name: url.lastPathComponent, path: url.path, reveals: action(for: url) == .reveal)
        return SessionText.openAction(result, UIText.words, terms: .mac)
    }

    @MainActor public static var opensOwnApp: (@MainActor () -> Void)?

    @MainActor
    public static func open(_ path: String) {
        if let web = SearchResult(name: "", path: path).webURL {
            NSWorkspace.shared.openWithoutWaiting(web)
            return
        }
        let url = URL(fileURLWithPath: path)
        DispatchQueue.global(qos: .userInitiated).async {
            let action = action(for: url), own = AppCopies.isOwn(AppCopies.bundleID(at: path))
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if own, let opensOwnApp { return opensOwnApp() }
                    if action == .reveal {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } else {
                        NSWorkspace.shared.openWithoutWaiting(url)
                    }
                }
            }
        }
    }
}
