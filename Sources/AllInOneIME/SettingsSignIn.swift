import AllInOneIMECore
import AppKit
import SwiftUI

extension SettingsView {
    var showsTheAccount: Bool { page == .ai && model.config.ai == .provider(.hosted) }

    @ViewBuilder var autocompleteSection: some View {
        let state = model.autocompleteState
        Section {
            Toggle(isOn: Binding(get: { state.on }, set: { model.switchAutocomplete($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    AutocompleteExampleTitle(title: Text(SettingsSpot.autocomplete.title))
                    Text(SettingsSpot.autocomplete.note ?? "").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let reason = state.reason {
                        HStack {
                            Text(AutocompleteSwitch.words.reason(reason)).font(.callout).foregroundStyle(.orange).fixedSize(
                                horizontal: false, vertical: true)
                            if reason == .signIn, !showsTheAccount || model.account != nil {
                                signInButtons(choosing: false).controlSize(.small)
                            }
                        }
                    }
                    if state.reason == .signIn, !showsTheAccount, let error = model.accountError {
                        Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(AutocompleteSwitch.words.destination(model.config)).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if state.reason != .signIn, let email = model.account?.email, model.config.ai != .provider(.hosted) {
                        HStack {
                            Text(tr("已登录：\(email)", "Signed in as \(email)")).font(.callout).foregroundStyle(.secondary)
                            Button(tr("退出", "Sign Out")) { model.signOut() }.controlSize(.small)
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
