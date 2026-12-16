import AllInOneIMECore
import AppKit
import UniformTypeIdentifiers

/// How `@open` opens a file on the Mac: most as Finder's double-click would, but a script or a program that opening would
/// run (a shell script, a `.command`, `.tool`, `.terminal` or `.term` file, a file with an execute bit) is shown in Finder
/// instead, selected, so one ⏎ on a row never runs anything (the user can still open it from there). Folders and app
/// bundles open.
/// On a volume that keeps no permissions (exFAT, FAT, a server's share), where every file shows an execute bit, the bit
/// says nothing: there what opening would run (a program or a script by its type, or what opens in a terminal or a
/// launcher) is shown in Finder, and documents open.
public enum FileOpenPolicy {
    public enum Action: Equatable, Sendable {
        case open
        /// Shown in Finder, selected (`NSWorkspace.activateFileViewerSelecting`).
        case reveal
    }

    /// What opening runs whatever its POSIX execute bit (Terminal scripts/sessions, Java archives, and script languages
    /// whose default handler or launcher executes `0644` files on APFS).
    static let runExtensions: Set<String> = [
        "command", "tool", "sh", "zsh", "bash", "pl", "py", "rb", "jar", "terminal", "term",
    ]

    /// What opening runs by its type, on a volume whose execute bit says nothing: a program (a Unix executable, a Java
    /// archive, a Windows `.exe`) or a script (shell, Perl, Python, Ruby: `public.script` covers them).
    static let runTypes: [UTType] = [.executable, .unixExecutable, .shellScript, .script]

    /// Apps that run what they're given to open, by bundle ID: terminals (which run a script they open) and the
    /// system's program and script launchers.
    static let runnerApps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
        "com.github.wez.wezterm", "dev.warp.Warp-Stable", "co.zeit.hyper", "org.tabby",
        "com.apple.JavaLauncher", "org.python.PythonLauncher",
    ]

    /// File systems whose permissions are made up (every file `rwx`), as `URLResourceValues.volumeTypeName` names them.
    static let permissionlessVolumes: Set<String> = ["msdos", "exfat", "ntfs", "smbfs", "afpfs", "webdav"]

    /// Whether the volume `url` is on keeps permissions, so an execute bit there was set on purpose. One whose type can't
    /// be read is taken to keep them (the bit then shows the file in Finder, the cautious side).
    public static func honoursExecuteBit(_ url: URL) -> Bool {
        honoursExecuteBit(volumeType: (try? url.resourceValues(forKeys: [.volumeTypeNameKey]))?.volumeTypeName)
    }

    static func honoursExecuteBit(volumeType: String?) -> Bool {
        volumeType.map { !permissionlessVolumes.contains($0.lowercased()) } ?? true
    }

    /// The bundle ID of the app Launch Services opens `url` with; nil when none would.
    public static func openingAppID(_ url: URL) -> String? {
        NSWorkspace.shared.urlForApplication(toOpen: url).flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    /// What ⏎ does to `url`. Reads its metadata (`readsMetadata` false: by its name only, for a file on a server that
    /// mustn't be asked anything): off the main thread. `volumeHonoursExecuteBit` asks the volume of a file with an
    /// execute bit whether that bit means anything (`honoursExecuteBit`; a test's own answer); `openingAppID`, where it
    /// doesn't, which app would open the file (`openingAppID`; a test's own answer).
    public static func action(for url: URL, readsMetadata: Bool = true,
                              volumeHonoursExecuteBit: (URL) -> Bool = FileOpenPolicy.honoursExecuteBit,
                              openingAppID: (URL) -> String? = FileOpenPolicy.openingAppID) -> Action {
        guard readsMetadata else { return runExtensions.contains(url.pathExtension.lowercased()) ? .reveal : .open }
        // Finder opens aliases and links at their targets, so judge what opening actually reaches.
        let linked = url.resolvingSymlinksInPath()
        let alias = (try? linked.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true
        // Never mounting its volume nor asking the user anything (a share's sign-in, "fix the alias"): this runs for the
        // rows of a search, as they are typed. An alias whose target isn't at hand is shown in Finder.
        let target = alias ? try? URL(resolvingAliasFileAt: linked, options: [.withoutUI, .withoutMounting]) : nil
        if alias && target == nil { return .reveal }
        let resolved = target?.resolvingSymlinksInPath() ?? linked
        let attributes = try? FileManager.default.attributesOfItem(atPath: resolved.path)
        if attributes?[.type] as? FileAttributeType == .typeDirectory { return .open }  // folders and app bundles
        if runExtensions.contains(url.pathExtension.lowercased()) || runExtensions.contains(resolved.pathExtension.lowercased()) {
            return .reveal
        }
        guard attributes?[.type] as? FileAttributeType == .typeRegular else { return .open }
        let permissions = (attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        if permissions & 0o111 != 0, volumeHonoursExecuteBit(resolved) { return .reveal }
        // Either the file has no execute bit, or it sits on a volume that keeps no permissions: reveal when Launch
        // Services takes it for a program or script, or its registered opener runs what it opens (e.g. `.fish` in kitty).
        return runsWhenOpened(resolved, openingAppID: openingAppID) ? .reveal : .open
    }

    /// Whether opening `url` runs it, judged without its permissions: Launch Services takes it for a program or a script
    /// (`install`, which Terminal runs; `run.py`; `run.jar`), or the app it opens in runs what it opens (a `.fish` script
    /// in kitty). One whose type can't be read is taken to run (the cautious side).
    static func runsWhenOpened(_ url: URL, openingAppID: (URL) -> String?) -> Bool {
        guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType else { return true }
        if runTypes.contains(where: { type.conforms(to: $0) }) { return true }
        return openingAppID(url).map { runnerApps.contains($0) } ?? false
    }

    /// What a row with `url` says ⏎ does: the row's own words (`SessionText.openAction`).
    public static func label(for url: URL) -> String {
        let result = SearchResult(name: url.lastPathComponent, path: url.path, reveals: action(for: url) == .reveal)
        return SessionText.openAction(result, UIText.words, terms: .mac)
    }

    /// What opening one of AllInOneIME's own apps does instead (`AppCopies.isOwn`): the input method shows its settings,
    /// in this process. Nil: they open as any app.
    @MainActor public static var opensOwnApp: (@MainActor () -> Void)?

    /// Opens an `@open` result (`path`): a web address in the default browser; a file as `action` says, its metadata read
    /// off the main thread, then opened or shown in Finder back on it. One of AllInOneIME's own apps (its Settings app, the
    /// input method) is the one running: `opensOwnApp`, never a copy on disk.
    @MainActor
    public static func open(_ path: String) {
        if let web = SearchResult(name: "", path: path).webURL {
            NSWorkspace.shared.open(web)
            return
        }
        let url = URL(fileURLWithPath: path)
        DispatchQueue.global(qos: .userInitiated).async {
            let action = action(for: url), own = AppCopies.isOwn(AppCopies.bundleID(at: path))
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if own, let opensOwnApp { return opensOwnApp() }
                    if action == .reveal { NSWorkspace.shared.activateFileViewerSelecting([url]) } else { _ = NSWorkspace.shared.open(url) }
                }
            }
        }
    }
}
