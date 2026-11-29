// The ways of KeySyncOffControllerTests in the child process of Review076SecondPassChild (compiled into it after the
// About review's, and asked by that suite's dispatch for a way none of the others knows): "API keys and passwords" turned
// off while the sync queue is busy with a round. Every keychain is in memory; nothing touches a real one, the network or
// iCloud.

enum KeySyncOffChild {
    static let ways = #"""

    extension P2 {
        /// Key sync on, iCloud Keychain holding OpenAI's key (the login keychain an older copy of it), the marker "done".
        /// A round holds the sync queue; meanwhile key sync is turned off (the config written, then `run` asks for the
        /// keys first, as Settings' switch does), and at once Gemini's key is saved here and OpenAI's removed (Remove…).
        static func keySyncTurnedOffDuringARound() {
            let sync = ICloudSyncController.shared
            let configURL = home.appendingPathComponent("sync-config.json")
            var config = Config.default
            config.iCloudSync.enabled = true
            config.iCloudSync.keys = true
            write(config, to: configURL)
            sync.engine = ICloudSyncEngine(folder: ICloudSyncFolder(url: home.appendingPathComponent("drive", isDirectory: true)),
                                           configURL: configURL, stateURL: home.appendingPathComponent("sync/state.json"),
                                           questionsURL: home.appendingPathComponent("sync/questions.json"))
            var (login, synced, replaced) = (APIKeys.Keychain.inMemory(), APIKeys.Keychain.inMemory(), APIKeys.Keychain.inMemory())
            (login.kind, synced.kind, replaced.kind) = (.legacy, .synced, .legacy)
            let (removed, saved) = (Provider.openai.rawValue, Provider.gemini.rawValue)
            _ = synced.write(removed, "sk-test-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
            _ = login.write(removed, "sk-test-old-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -3600))
            let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
            sync.keys = stores
            try? FileManager.default.createDirectory(at: sync.keysSyncedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(KeySync.Marker.done.text.utf8).write(to: sync.keysSyncedURL)
            let busy = DispatchSemaphore(value: 0)
            sync.queue.async { busy.wait() }
            config.iCloudSync.keys = false
            write(config, to: configURL)
            sync.keySyncOnQueue()
            say("offAtOnce", !stores.syncing)
            say("saved", stores.store.write(saved, "sk-test-new-EXAMPLE", "AllInOneIME: Gemini", "", "MPLE", Date()) == .ok)
            say("removed", stores.store.delete(removed) == .ok)
            say("syncedDuring", synced.read(removed) == "sk-test-EXAMPLE" && synced.attributes(saved) == nil)
            busy.signal()
            sync.queue.sync {}
            pump(0.2)
            say("syncedRemoved", synced.read(removed) ?? "none")
            say("syncedSaved", synced.read(saved) ?? "none")
            say("loginRemoved", login.read(removed) ?? "none")
            say("loginSaved", login.read(saved) ?? "none")
            say("marker", KeySync.Marker.read(at: sync.keysSyncedURL).map { $0.text.replacingOccurrences(of: "\n", with: "|") } ?? "none")
        }

        static func keySyncOff(_ way: String) -> Bool {
            switch way {
            case "key-sync-off-during-a-round": keySyncTurnedOffDuringARound()
            default: return false
            }
            return true
        }
    }
    """#
}
