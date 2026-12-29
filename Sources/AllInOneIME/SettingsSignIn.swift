import AllInOneIMECore
import AppKit
import SwiftUI

extension SettingsView {
    var showsTheAccount: Bool { (page == .connection || showsConnectionInline) && model.config.ai == .provider(.hosted) }

    @ViewBuilder var autocompleteSection: some View {
        let state = model.autocompleteState
        BlockSection {
            BlockToggle(isOn: Binding(get: { state.on }, set: { model.switchAutocomplete($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    titled(.autocomplete)
                    if let reason = state.reason {
                        HStack {
                            Text(AutocompleteSwitch.words.reason(reason)).font(.callout).foregroundStyle(Color.warningText).fixedSize(horizontal: false, vertical: true)
                            if reason == .signIn, !showsTheAccount { signInButtons(choosing: false).controlSize(.small) }
                        }
                    }
                    if state.reason == .signIn, !showsTheAccount, let error = model.accountError {
                        Text(error).font(.callout).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(AutocompleteSwitch.words.destination(model.config)).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if state.reason != .signIn, model.isSignedIn, model.config.ai != .provider(.hosted) {
                        HStack {
                            Text(model.signedInLine).font(.callout).foregroundStyle(.secondary)
                            Button(tr("退出", "Sign Out")) { model.signOut() }.controlSize(.small)
                        }
                        if let error = model.accountError {
                            Text(error).font(.callout).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .disabled(!model.canSwitchAutocomplete)
            .settingsRow(.autocomplete, shown: model.spot)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder func signInButtons(choosing: Bool) -> some View {
        if HostedService.googleEnabled {
            Button(tr("用 Google 登录", "Sign in with Google")) { model.signIn(.google, choosing: choosing) }.disabled(model.accountBusy)
        }
        Button(tr("用邮箱登录 / 注册", "Sign in / Sign up with Email")) {
            if choosing { model.signIn(.email) } else { model.signInAtTheSwitch() }
        }
        .disabled(model.accountBusy)
        if model.accountBusy { ProgressView().controlSize(.small) }
    }
}

extension SettingsModel {
    var isSignedIn: Bool { aiFacts.hostedSignedIn && !AutocompleteSwitch.cloudState().signedOut }

    var signedInLine: String {
        guard let email = account?.email else { return tr("已登录", "Signed in") }
        return tr("已登录：\(email)", "Signed in as \(email)")
    }

    func refreshAccount() {
        guard persists, HostedService.isConfigured else { return }
        accountRefresh?.cancel()
        accountRefresh = Task { [weak self] in
            do {
                let account = try await HostedAccount.current()
                guard !Task.isCancelled else { return }
                let changed = self?.changes(account) == true
                if let account { self?.account = account } else { self?.nowSignedOut() }
                if changed { self?.cloudAccountChanged() } else if account == nil { self?.refreshKeys() }
                self?.accountError = nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.accountError = UIText.describe(error)
            }
        }
    }

    func nowSignedIn(_ account: HostedAccount) {
        accountRefresh?.cancel()
        self.account = account
        accountError = nil
    }

    func signOut() {
        accountRefresh?.cancel()
        do {
            try HostedAccount.signOut()
            nowSignedOut()
            accountError = nil
            cloudAccountChanged()
        } catch {
            accountError = UIText.describe(error)
        }
    }

    private func nowSignedOut() {
        account = nil
        keySources[.hosted] = APIKeys.Source.none
    }

    func setAutocomplete(_ on: Bool) {
        config.turnAutocomplete(on)
        save()
        if persists { AutocompleteSwitch.store.switched(on: on) }
    }

    var canSwitchAutocomplete: Bool { !accountBusy && autocompleteState.available }

    func switchAutocomplete(_ on: Bool) {
        if on, autocompleteState.reason == .signIn { signInAtTheSwitch() } else { setAutocomplete(on) }
    }

    static var signInFromTheSwitch: @MainActor (SettingsModel) -> Void = { $0.signIn(.email, choosing: false) }

    func signInAtTheSwitch() {
        guard !accountBusy else { return }
        Self.signInFromTheSwitch(self)
    }

    func signedIn(atTheSwitch: Bool) {
        if atTheSwitch {
            setAutocomplete(true)
        } else if config.cloudAutocompleteMac != nil {
            config.cloudAutocompleteMac = nil
            save()
        }
    }

    func changes(_ fresh: HostedAccount?) -> Bool {
        if fresh == nil, keyState(.hosted).isSet { return true }
        if let account, account.plan != fresh?.plan { return true }
        return AutocompleteSwitch.cloudState().usedUp && (fresh?.autocompleteRemaining ?? 0) > 0
    }

    func cloudAccountChanged() {
        refreshKeys()
        AutocompleteSwitch.cloudAccountChanged()
    }

    func subscribe() {
        guard let account, let sub = account.sub, let url = HostedService.checkoutURL(sub: sub, email: account.email) else { return }
        NSWorkspace.shared.openWithoutWaiting(url)
    }

    func manageSubscription() {
        guard let url = URL(string: HostedService.portalLink), !HostedService.portalLink.isEmpty else { return }
        NSWorkspace.shared.openWithoutWaiting(url)
    }
}
