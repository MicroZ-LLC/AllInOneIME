import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import AuthenticationServices
import SwiftUI

final class AuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? SettingsWindow.shared.window ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}
