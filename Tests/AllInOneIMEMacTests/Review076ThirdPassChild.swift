enum Review076ThirdPassChild {
    static let ways = #"""

    extension P2 {

        static func copyBackChangedAfterFailedListing() {
            let sync = ICloudSyncController.shared
            let configURL = home.appendingPathComponent("sync-config.json")
            var config = Config.default
            config.iCloudSync.keys = false
            write(config, to: configURL)
            sync.engine = ICloudSyncEngine(folder: ICloudSyncFolder(url: home.appendingPathComponent("drive", isDirectory: true)),
                                           configURL: configURL, stateURL: home.appendingPathComponent("sync/state.json"),
                                           questionsURL: home.appendingPathComponent("sync/questions.json"))
            var (login, synced, replaced) = (APIKeys.Keychain.inMemory(), APIKeys.Keychain.inMemory(), APIKeys.Keychain.inMemory())
            let (removed, saved) = (Provider.openai.rawValue, Provider.gemini.rawValue)
            let then = Date(timeIntervalSinceNow: -3600)
            for account in [removed, saved] {
                _ = login.write(account, "sk-test-EXAMPLE", "AllInOneIME: \(account)", "", "MPLE", then)
                _ = synced.write(account, "sk-test-EXAMPLE", "AllInOneIME: \(account)", "", "MPLE", then)
            }
            let failures = Locked(initialState: 1)
            let accounts = synced.accounts
            synced.listing = {
                if failures.withLock({ left in defer { left -= 1 }; return left > 0 }) { throw APIKeys.KeychainError(status: -25308, message: nil) }
                return accounts()
            }
            let stores = KeySync.Stores(login: login, synced: synced, replaced: replaced)
            sync.keys = stores
            try? FileManager.default.createDirectory(at: sync.keysSyncedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(KeySync.Marker.done.text.utf8).write(to: sync.keysSyncedURL)
            sync.start()
            sync.queue.sync {}
            pump(0.2)
            say("notListedYet", failures.withLock { $0 } <= 0 && KeySync.Marker.read(at: sync.keysSyncedURL) == .done)
            say("removed", stores.store.delete(removed) == .ok && login.read(removed) == nil)
            say("saved", stores.store.write(saved, "sk-test-new-EXAMPLE", "AllInOneIME: Gemini", "", "MPLE", Date()) == .ok)
            sync.keySyncOnQueue()
            sync.queue.sync {}
            pump(0.2)
            say("listed", failures.withLock { $0 } < 0)
            say("removedKey", login.read(removed) ?? "none")
            say("savedKey", login.read(saved) ?? "none")
            say("marker", KeySync.Marker.read(at: sync.keysSyncedURL).map { $0.text.replacingOccurrences(of: "\n", with: "|") } ?? "none")
        }

        static func settingsTold() {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            let url = home.appendingPathComponent("config.json")
            var config = Config.default
            config.uiLanguage = "en"
            write(config, to: url)
            SettingsWindow.shared.show(page: .ai, spot: nil, card: nil)
            let model = SettingsWindow.shared.settings
            pump(1)
            say("shown", SettingsWindow.shared.isVisible)
            func mark(_ name: String) -> String {
                let folder = home.appendingPathComponent(name, isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                _ = try? Data(contentsOf: folder.appendingPathComponent("config.json"))
                return folder.appendingPathComponent("config.json").path
            }
            let tellings: [(AIChoice, () -> Void)] = [
                (.provider(.openai), { NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil) }),
                (.provider(.gemini), {
                    NotificationCenter.default.post(name: .allInOneIMEFocusAPIKey, object: nil, userInfo: ["provider": Provider.gemini.rawValue])
                }),
            ]
            for (step, (ai, tell)) in tellings.enumerated() {
                config.ai = ai
                write(config, to: url)
                _ = LiveConfig.current
                say("from\(step)", mark("from\(step)"))
                tell()
                say("reloaded\(step)", pump(3) { model.config.ai == ai })
                pump(0.5)
                say("to\(step)", mark("to\(step)"))
            }
            say("config", url.path)
        }

        static func third(_ way: String) -> Bool {
            switch way {
            case "copy-back-changed-later": copyBackChangedAfterFailedListing()
            case "settings-told": settingsTold()
            default: return false
            }
            return true
        }
    }
    """#
}
