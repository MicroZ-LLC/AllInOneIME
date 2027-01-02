import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import AuthenticationServices
import SwiftUI

extension SettingsModel {
    func signIn(_ method: HostedSignIn.Method, choosing: Bool = true) {
        let signIn = HostedSignIn()
        accountBusy = true
        dropAccountRefresh()
        let session = ASWebAuthenticationSession(url: signIn.authorizationURL(method),
                                                 callbackURLScheme: HostedService.callbackScheme) { [weak self] url, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.accountBusy = false }
                if let error {
                    if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                        self.accountError = error.localizedDescription
                    }
                    return
                }
                guard let url, let code = signIn.code(from: url) else {
                    self.accountError = tr("没有拿到登录结果", "The sign-in didn't come back")
                    return
                }
                do {
                    let idToken = try await signIn.idToken(for: code)
                    self.account = try await HostedAccount.signIn(idToken: idToken)
                    if choosing { self.choose(.provider(.hosted)) }
                    self.signedIn(atTheSwitch: !choosing)
                    self.cloudAccountChanged()
                } catch {
                    self.accountError = UIText.describe(error)
                }
            }
        }
        session.presentationContextProvider = presenter
        session.prefersEphemeralWebBrowserSession = false
        authSession = session
        if !session.start() {
            accountBusy = false
            accountError = tr("无法打开登录页面", "Couldn't open the sign-in page")
        }
    }
}
