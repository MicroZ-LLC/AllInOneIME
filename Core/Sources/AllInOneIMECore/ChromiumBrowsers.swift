import Foundation

/// The Chromium browsers by bundle id (the Mac's), their beta, dev and nightly builds too. A web app one of them installed
/// ("Install page as app") is "<its id>.app.<the app's>". Here for the session (`FieldInfo.chromiumBrowser`) and the
/// Mac's shell alike (`ChromiumApps.browsers`).
public enum ChromiumBrowsers {
    public static let ids: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "org.chromium.Chromium",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.microsoft.edgemac.Dev", "com.microsoft.edgemac.Canary",
        "com.brave.Browser", "com.brave.Browser.beta", "com.brave.Browser.nightly",
        "company.thebrowser.Browser", "company.thebrowser.dia",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX",
        "ru.yandex.desktop.yandex-browser", "com.naver.Whale",
    ]

    /// Whether `bundleID` is one of `ids`, or a web app of one.
    public static func contains(_ bundleID: String) -> Bool {
        ids.contains(bundleID) || ids.contains { bundleID.hasPrefix($0 + ".app.") }
    }
}
