import AllInOneIMECore
import AppKit
import SwiftUI

extension SettingsView {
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
    func setAutocomplete(_ on: Bool) {
        config.turnAutocomplete(on)
        save()
        if persists { AutocompleteSwitch.store.switched(on: on) }
    }

    var canSwitchAutocomplete: Bool {
        let state = autocompleteState
        return !accountBusy && (state.available || state.reason == .signIn)
    }

    func switchAutocomplete(_ on: Bool) {
        if on, autocompleteState.reason == .signIn { signInAtTheSwitch() } else { setAutocomplete(on) }
    }

    static var signInFromTheSwitch: @MainActor (SettingsModel) -> Void = { $0.signIn(.email, choosing: false) }

    func signInAtTheSwitch() {
        guard !accountBusy else { return }
        Self.signInFromTheSwitch(self)
    }

    func signedIn(atTheSwitch: Bool) {
        guard config.provider == .hosted else { return }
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
