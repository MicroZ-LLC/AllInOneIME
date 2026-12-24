import AllInOneIMECore
import Foundation

extension SettingsModel {
    func reloadIfChangedOffMain(attempts: Int = 3, then done: @escaping @MainActor () -> Void) {
        guard persists else { return done() }
        let (url, date) = (store.configURL, store.fileDate)
        Task { [weak self] in
            let read = await Task.detached(priority: .userInitiated) { SettingsStore.FileRead(url, since: date) }.value
            guard let self else { return done() }
            take(read, since: date, attempts: attempts, then: done)
        }
    }

    func take(_ read: SettingsStore.FileRead?, since date: Date?, attempts: Int, then done: @escaping @MainActor () -> Void) {
        if let read, !store.reloadIfChanged(read), store.fileDate != date, attempts > 1 {
            return reloadIfChangedOffMain(attempts: attempts - 1, then: done)
        }
        done()
    }

    func reloadIfChangedOffMainForKeyWindow() {
        reloadIfChangedOffMain { [weak self] in
            guard let self, config.provider == .bedrock else { return }
            aws.refresh(profile: config.awsProfile)
        }
    }

    func reloadIfChangedOffMain(showingKeyOf note: Notification, then done: @escaping @MainActor (Provider, _ inUse: Bool) -> Void) {
        let provider = (note.userInfo?["provider"] as? String).flatMap(Provider.init(rawValue:))
        reloadIfChangedOffMain { [weak self] in
            guard let self, let provider else { return }
            done(provider, provider == config.provider)
        }
    }
}

extension SettingsWindow {
    func readAgain(_ model: SettingsModel) {
        UIText.choice = model.config.uiLanguage
        model.reloadIfChangedOffMain { [weak self] in
            guard UIText.choice != model.config.uiLanguage else { return }
            UIText.choice = model.config.uiLanguage
            self?.window?.title = Self.title
        }
    }
}
