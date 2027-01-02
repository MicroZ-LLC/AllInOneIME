import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func refreshKeys() {
        let providers = Provider.allCases.filter { $0 != .bedrock }
        guard persists, Self.looksUpKeys else {
            if !keysShown { keySources = Dictionary(uniqueKeysWithValues: providers.map { ($0, APIKeys.Source.none) }) }
            return
        }
        keyLookups += 1
        let lookup = AIConfigSession.keySource, generation = keyLookups
        Task.detached {
            let (sources, endings, hosts) = SettingsStore.keyStates(providers, lookup: lookup)
            await MainActor.run { [weak self] in
                guard let self, self.keyLookups == generation else { return }
                (self.keySources, self.keyEndings, self.keyHosts) = (sources, endings, hosts)
            }
        }
    }

    func showKeys(_ sources: [Provider: APIKeys.Source], endings: [Provider: String] = [:]) {
        keySources = sources
        keyEndings = endings
        keysShown = true
    }

    func saveKeyAndUse(_ key: String, for provider: Provider) {
        guard persists, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        saveKey(key, for: provider)
        guard keyError == nil else { return }
        chooseAndCollapse(.provider(provider))
        runTest()
    }

    func saveKey(_ key: String, for provider: Provider) {
        guard persists, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        keyError = store.saveKey(key, for: provider)
        refreshKeys()
    }

    func removeKey(_ provider: Provider) {
        guard persists else { return }
        keyError = store.removeKey(provider)
        refreshKeys()
    }

    func keyStatus(_ provider: Provider) -> String {
        keyState(provider).text(missing: tr("还没有 API key", "No API key yet"))
    }

    func providerSettings(_ provider: Provider) -> ProviderSettings { store.providerSettings(provider) }

    func setProviderSettings(_ settings: ProviderSettings, for provider: Provider) {
        store.setProviderSettings(settings, for: provider)
    }
}
