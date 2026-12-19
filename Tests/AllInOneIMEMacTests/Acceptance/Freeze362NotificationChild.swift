// The child of Freeze362NotificationHopTests: the input method's own code (all of Sources/AllInOneIME, compiled with
// Swift's dynamic actor-isolation checks, `-enable-actor-data-race-checks`: a main-actor closure that runs off the main
// thread stops the process), the real Settings window opened on each page in turn, and one notification posted from a
// thread of its own after each page is up. It prints PAGE <name> before each and DONE at the end, so where it stopped
// is told. A keychain in memory and a stub for every request keep it offline (the SettingsOffMainTests setup).
enum Freeze362NotificationChild {
    static let source = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import Combine
        import OSLog
        import SwiftUI

        enum Freeze362NotificationChild {
            static func say(_ line: String) { print(line); fflush(stdout) }

            static func pump(_ seconds: TimeInterval) {
                let end = Date().addingTimeInterval(seconds)
                while Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            }

            static func notification(_ way: String) -> Notification? {
                switch way {
                case "reopened": return Notification(name: .allInOneIMESettingsReopened, object: nil, userInfo: ["page": SettingsPage.ai.rawValue])
                case "show-page": return Notification(name: .allInOneIMEShowSettingsPage, object: nil, userInfo: ["page": SettingsPage.ai.rawValue])
                case "focus-key": return Notification(name: .allInOneIMEFocusAPIKey)
                case "suggestions": return Notification(name: .allInOneIMESuggestionsChanged)
                case "config-changed": return Notification(name: .allInOneIMEConfigChanged)
                case "became-key": return Notification(name: NSWindow.didBecomeKeyNotification)
                case "resigned-key": return Notification(name: NSWindow.didResignKeyNotification)
                case "became-active": return Notification(name: NSApplication.didBecomeActiveNotification)
                default: return nil
                }
            }

            @MainActor static func run(_ way: String) {
                guard let note = notification(way) else { say("FAIL unknown way \(way)"); _exit(2) }
                NSApplication.shared.setActivationPolicy(.accessory)
                URLProtocol.registerClass(StubService.self)
                APIKeys.keychain = APIKeys.Keychain.inMemory()
                let started = Date()
                let model = SettingsWindow.shared.settings
                // The models the pages observe, watched as the input method watches them: told when one is sent off the
                // main thread (the notification's closure, run on the posting thread, changed it there).
                let report: @Sendable (String) -> Void = { told in say("OFFMAIN " + told.prefix(80)) }
                let watches = [OffMainPublishLog.watch(model, report: report), OffMainPublishLog.watch(model.aws, report: report),
                               OffMainPublishLog.watch(AssistantModel.shared, report: report),
                               OffMainPublishLog.watch(CodingPackManager.shared, report: report),
                               OffMainPublishLog.watch(LanguagePackManager.shared, report: report),
                               OffMainPublishLog.watch(ExtensionSourceController.shared, report: report),
                               OffMainPublishLog.watch(UpdateController.shared, report: report)]
                for page in SettingsPage.allCases {
                    say("PAGE \(page.rawValue)")
                    SettingsWindow.shared.show(page: page)
                    pump(0.8)
                    let posted = DispatchSemaphore(value: 0)
                    Thread {
                        NotificationCenter.default.post(note)
                        posted.signal()
                    }.start()
                    while posted.wait(timeout: .now()) == .timedOut { pump(0.05) }
                    pump(0.5)
                }
                say("WATCHES \(watches.count)")
                // SwiftUI's and AppKit's runtime issues about threads, read back from this process's own log.
                if let store = try? OSLogStore(scope: .currentProcessIdentifier),
                   let entries = try? store.getEntries(at: store.position(date: started)) {
                    for case let entry as OSLogEntryLog in entries where entry.subsystem == "com.apple.runtime-issues"
                        && entry.composedMessage.lowercased().contains("thread") {
                        say("ISSUE " + entry.composedMessage.prefix(100))
                    }
                }
                say("DONE")
                _exit(0)
            }
        }

        /// Every request answered with 404, nothing leaves the Mac.
        final class StubService: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                guard let url = request.url else { return }
                if let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil) {
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                }
                client?.urlProtocol(self, didLoad: Data("{}".utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }
        """#
}
