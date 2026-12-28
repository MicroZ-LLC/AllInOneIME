enum KeySyncOffChild {
    static let ways = #"""

    extension P2 {
        struct KeySyncOff {
            let stores: KeySync.Stores
            let login: APIKeys.Keychain, synced: APIKeys.Keychain
            var config: Config
            let configURL: URL
            let busy = DispatchSemaphore(value: 0)
        }

        static func keySyncOffRoundGoingOn() -> KeySyncOff {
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
            _ = synced.write("openai", "sk-test-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
            _ = login.write("openai", "sk-test-old-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -3600))
            let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, syncing: true)
            sync.keys = stores
            try? FileManager.default.createDirectory(at: sync.keysSyncedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(KeySync.Marker.done.text.utf8).write(to: sync.keysSyncedURL)
            let off = KeySyncOff(stores: stores, login: login, synced: synced, config: config, configURL: configURL)
            let busy = off.busy
            sync.queue.async { busy.wait() }
            sync.run()
            say("running", sync.running)
            return off
        }

        static func keySyncOffThenSaveAndRemove(_ off: KeySyncOff) {
            let sync = ICloudSyncController.shared
            say("offAtOnce", !off.stores.syncing)
            say("saved", off.stores.store.write("gemini", "sk-test-new-EXAMPLE", "AllInOneIME: Gemini", "", "MPLE", Date()) == .ok)
            say("removed", off.stores.store.delete("openai") == .ok)
            say("syncedDuring", off.synced.read("openai") == "sk-test-EXAMPLE" && off.synced.attributes("gemini") == nil)
            off.busy.signal()
            var idle = 0
            pump(30) {
                sync.queue.sync {}
                idle = sync.running ? 0 : idle + 1
                return idle > 20
            }
            say("syncedRemoved", off.synced.read("openai") ?? "none")
            say("syncedSaved", off.synced.read("gemini") ?? "none")
            say("loginRemoved", off.login.read("openai") ?? "none")
            say("loginSaved", off.login.read("gemini") ?? "none")
            say("stillOff", !off.stores.syncing)
            say("marker", KeySync.Marker.read(at: sync.keysSyncedURL).map { $0.text.replacingOccurrences(of: "\n", with: "|") } ?? "none")
        }

        static func keySyncTurnedOffDuringARound() {
            var off = keySyncOffRoundGoingOn()
            off.config.iCloudSync.keys = false
            write(off.config, to: off.configURL)
            ICloudSyncController.shared.syncNow()
            keySyncOffThenSaveAndRemove(off)
        }

        static func removedFromICloudDuringARound() {
            var off = keySyncOffRoundGoingOn()
            off.config.iCloudSync.enabled = false
            write(off.config, to: off.configURL)
            ICloudSyncController.shared.removeFromICloud { _ in }
            keySyncOffThenSaveAndRemove(off)
        }

        static func keySyncTurnedOffWhileTurningOn() {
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
            _ = login.write("gemini", "sk-test-gemini-EXAMPLE", "AllInOneIME: Gemini", "", "MPLE", Date(timeIntervalSinceNow: -60))
            _ = login.write("openai", "sk-test-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date(timeIntervalSinceNow: -60))
            let (reached, release) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
            let armed = Locked(initialState: true)
            var quiet = login
            let read = login.read
            quiet.read = { account in
                let key = read(account)
                if armed.withLock({ on in defer { on = false }; return on }) {
                    reached.signal()
                    _ = release.wait(timeout: .now() + 20)
                }
                return key
            }
            let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced, quietLogin: quiet)
            sync.keys = stores
            try? FileManager.default.removeItem(at: sync.keysSyncedURL)
            sync.keySyncOnQueue(atLaunch: true)
            say("paused", reached.wait(timeout: .now() + 10) == .success)
            config.iCloudSync.keys = false
            write(config, to: configURL)
            sync.syncNow()
            say("offAtOnce", !stores.syncing)
            release.signal()
            var idle = 0
            pump(30) {
                sync.queue.sync {}
                idle = sync.running ? 0 : idle + 1
                return idle > 20
            }
            say("syncedKeys", synced.accounts().sorted().joined(separator: ","))
            say("loginKeys", login.accounts().sorted().map { "\($0)=\(login.read($0) ?? "none")" }.joined(separator: ","))
            say("stillOff", !stores.syncing)
            say("marker", KeySync.Marker.read(at: sync.keysSyncedURL).map { $0.text.replacingOccurrences(of: "\n", with: "|") } ?? "none")
        }

        static func keySyncOffSavedThenOnAgain() {
            let sync = ICloudSyncController.shared
            var off = keySyncOffRoundGoingOn()
            off.config.iCloudSync.keys = false
            write(off.config, to: off.configURL)
            sync.keySyncAtOnce()
            say("offAtOnce", !off.stores.syncing)
            say("saved", off.stores.store.write("openai", "sk-test-new-EXAMPLE", "AllInOneIME: OpenAI", "api.openai.com", "MPLE", Date()) == .ok)
            say("syncedDuring", off.synced.read("openai") == "sk-test-EXAMPLE")
            off.config.iCloudSync.keys = true
            write(off.config, to: off.configURL)
            off.busy.signal()
            var idle = 0
            pump(30) {
                sync.queue.sync {}
                idle = sync.running ? 0 : idle + 1
                return idle > 20
            }
            say("syncedOpenAI", off.synced.read("openai") ?? "none")
            say("loginOpenAI", off.login.read("openai") ?? "none")
            say("syncing", off.stores.syncing)
        }

        static func keySyncOff(_ way: String) -> Bool {
            switch way {
            case "key-sync-off-saved-then-on-again": keySyncOffSavedThenOnAgain()
            case "key-sync-off-during-a-round": keySyncTurnedOffDuringARound()
            case "remove-from-icloud-during-a-round": removedFromICloudDuringARound()
            case "key-sync-off-while-turning-on": keySyncTurnedOffWhileTurningOn()
            default: return false
            }
            return true
        }
    }
    """#
}
