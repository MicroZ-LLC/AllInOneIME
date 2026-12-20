import AllInOneIMECore
import AllInOneIMEMac
import Foundation

enum LiveExtensions {
    private static var index = ExtensionIndex.empty
    private static var indexed: [ExtensionStore.Folder]?
    private static var rebuilding = false
    private static var rebuildAgain = false
    private static let cache = ExtensionCache()
    static var changed: () -> Void = {}

    static func prepare(_ config: Config) {
        _ = current(config)
    }

    static func current(_ config: Config, rescan: Bool = false) -> ExtensionIndex {
        let folders = ExtensionSourceGate.folders(config, found: found, recheck: rescan)
        if rescan || folders != indexed { rebuild(folders) }
        return index
    }

    static func load(_ config: Config) -> ExtensionIndex {
        let folders = ExtensionSourceGate.folders(config, found: found, recheck: true)
        let built = ExtensionStore.load(folders, cache: cache).numbered(after: index)
        index = built
        indexed = folders
        return index
    }

    private static func rebuild(_ folders: [ExtensionStore.Folder]) {
        guard !rebuilding else {
            rebuildAgain = true
            return
        }
        rebuilding = true
        let (cache, before) = (self.cache, index)
        DispatchQueue.global(qos: .utility).async {
            let built = ExtensionStore.load(folders, cache: cache).numbered(after: before)
            DispatchQueue.main.async {
                if built.generation != before.generation, !built.commands.isEmpty || !built.skipped.isEmpty {
                    log.notice("extensions: \(built.commands.count) commands, \(built.bundles.count) bundles, \(built.skipped.count) skipped, \(built.identical.count) identical copies left out")
                }
                let (taken, landed) = built.lands(on: index, builtFrom: before)
                if taken { index = built }
                indexed = folders
                rebuilding = false
                if landed { changed() }
                if rebuildAgain {
                    rebuildAgain = false
                    rebuild(ExtensionSourceGate.folders(LiveConfig.current, found: found))
                }
            }
        }
    }

    private static let foundKey = "raycastScriptFolders"

    static var found: [String] {
        get { shownFound ?? UserDefaults.standard.stringArray(forKey: foundKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: foundKey) }
    }

    static var shownFound: [String]?

    private static var lastDiscovery: Date?
    private static var discovering = false
    static let discoveryInterval: TimeInterval = 5 * 60

    static func discoverIfDue(_ config: Config, force: Bool = false, done: (() -> Void)? = nil) {
        guard config.findRaycastScripts, !discovering else { return }
        if !force, let lastDiscovery, Date().timeIntervalSince(lastDiscovery) < discoveryInterval { return }
        discovering = true
        lastDiscovery = Date()
        DispatchQueue.global(qos: .utility).async {
            let folders = ExtensionStore.discover()
            DispatchQueue.main.async {
                discovering = false
                if folders != found {
                    found = folders
                    log.notice("extensions: \(folders.count) Raycast script folders found by Spotlight")
                }
                done?()
            }
        }
    }

    static func loadInBackground(_ config: Config, done: @escaping @MainActor (ExtensionIndex) -> Void) {
        let folders = ExtensionSourceGate.folders(config, found: found, recheck: true)
        let (cache, before) = (self.cache, index)
        DispatchQueue.global(qos: .userInitiated).async {
            let built = ExtensionStore.load(folders, cache: cache).numbered(after: before)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let (taken, landed) = built.lands(on: index, builtFrom: before)
                    if taken {
                        index = built
                        indexed = folders
                    }
                    done(built)
                    if landed { changed() }
                }
            }
        }
    }

    static func preferences(of bundle: ExtensionBundle, config: Config) -> [String: String] {
        var stored = config.extensionPreferences[bundle.name] ?? [:]
        for preference in bundle.preferences where preference.kind == .password {
            stored[preference.name] = APIKeys.keychainKey(account: ExtensionBundle.Preference.keychainAccount(bundle: bundle.name,
                                                                                                             name: preference.name))
        }
        return bundle.values(stored)
    }
}
