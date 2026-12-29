import Foundation
import Testing

struct SignOutOfflineTests {
    static let output = Result { try SettingsOffMainTests.run("signOut") }

    private func lines() throws -> [String] { try Self.output.get().split(separator: "\n").map(String.init) }

    @Test(arguments: ["cloud", "autocomplete"])
    func whoIsSignedInCanSignOutWhileTheServiceCantBeReached(_ place: String) throws {
        let lines = try lines()
        #expect(lines.contains("UNREACHABLE \(place) account=false key=true signOut=1 signIn=0"), "\(lines)")
        #expect(lines.contains("PRESSED \(place) pressed=true key=false signOut=0 error=false"), "\(lines)")
        #expect(lines.last == "DONE", "\(lines)")
    }

    @Test func theErrorAndRefreshShowBesideTheSignOut() throws {
        let lines = try lines()
        #expect(lines.contains("OFFERED cloud error=true refresh=1"), "\(lines)")
        #expect(lines.contains("OFFERED autocomplete error=true refresh=0"), "\(lines)")
    }

    @Test func signingOutWhileTheAccountIsAskedForLeavesNoAccountAndNoError() throws {
        let lines = try lines()
        for answer in ["unreachable", "answered"] {
            #expect(lines.contains("MEANWHILE \(answer) asked=true key=false account=false error=false signOut=0 signIn=1"), "\(answer): \(lines)")
        }
    }

    @Test(arguments: ["signOut", "ended"])
    func theSignInShowsAtOnceWhileTheKeysAreStillLookedUp(_ way: String) throws {
        let lines = try lines()
        #expect(lines.contains("ATONCE \(way) looking=true key=false signOut=0 signIn=1"), "\(lines)")
    }

    @Test func aLateLookupOfTheKeyTheServiceEndedDoesntBringTheSignOutBack() throws {
        let lines = try lines()
        #expect(lines.contains("LATEKEY looking=true key=false signOut=0 signIn=1"), "\(lines)")
    }

    @Test func theSignOutWaitsWhileASignInIsUnderWay() throws {
        let lines = try lines()
        #expect(lines.contains("UNDERWAY during=false after=true key=true"), "\(lines)")
    }

    @Test func aLateAnswerForTheEarlierSignInDoesntReplaceTheNewOne() throws {
        let lines = try lines()
        for answer in ["unreachable", "answered"] {
            #expect(lines.contains("AGAIN \(answer) asked=true opened=1 email=a@example.org error=false"), "\(answer): \(lines)")
        }
    }

    @Test func aLateAnswerDoesntHideWhyASignInFailed() throws {
        let lines = try lines()
        #expect(lines.contains("FAILED asked=true first=true later=true"), "\(lines)")
    }

    @Test func aReachableServiceShowsTheEmailAndNobodySignedInSeesTheSignInOnly() throws {
        let lines = try lines()
        #expect(lines.contains("REACHABLE email=true signOut=1 signIn=0"), "\(lines)")
        #expect(lines.contains("NOBODY signOut=0 signIn=1"), "\(lines)")
        for account in [false, true] {
            #expect(lines.contains("ENDED account=\(account) key=true signOut=0 signIn=1"), "a sign-in the service ended isn't asked for again: \(lines)")
        }
    }

    @Test(arguments: ["cloud", "autocomplete"])
    func aSignOutTheKeychainRefusesSaysSoAndStaysSignedIn(_ place: String) throws {
        let lines = try lines()
        #expect(lines.contains("REFUSED \(place) pressed=true key=true account=true signOut=1 signIn=0 before=false error=true"), "\(lines)")
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AppKit
        import SwiftUI

        func stop(_ why: String) -> Never {
            SettingsOffMainChild.say("FAIL " + why)
            _exit(2)
        }

        final class CloudWire: URLProtocol, @unchecked Sendable {
            struct Way { var reachable = false, status = 200, delay: TimeInterval = 0, asked = 0 }
            private static let lock = NSLock()
            nonisolated(unsafe) private static var way = Way()
            static var now: Way { lock.withLock { way } }
            static func set(reachable: Bool, status: Int = 200, delay: TimeInterval = 0) {
                lock.withLock { way = Way(reachable: reachable, status: status, delay: delay) }
            }

            override class func canInit(with request: URLRequest) -> Bool { request.url?.path.hasSuffix("/me") == true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                let way = Self.lock.withLock { () -> Way in
                    Self.way.asked += 1
                    return Self.way
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + way.delay) { [self] in
                    if !Self.lock.withLock({ stopped }) { answer(way) }
                }
            }

            private func answer(_ way: Way) {
                guard way.reachable, let url = request.url,
                      let response = HTTPURLResponse(url: url, statusCode: way.status, httpVersion: "HTTP/1.1", headerFields: nil) else {
                    client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                    return
                }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"email":"someone@example.com","freeLimit":20,"freeRemaining":19,"credits":0,"plan":"free"}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }

            private var stopped = false
            override func stopLoading() { Self.lock.withLock { stopped = true } }
        }

        struct SignOutPlace: View {
            @ObservedObject var model: SettingsModel
            let cloud: Bool
            var body: some View {
                Form {
                    if cloud {
                        SettingsView(model: model, page: .connection).hostedSettings
                    } else {
                        SettingsView(model: model, page: .autocomplete).autocompleteSection
                    }
                }
                .formStyle(.grouped)
            }
        }

        @MainActor
        enum SignOutOfflineChild {
            static let signOut = tr("退出", "Sign Out"), refresh = tr("刷新", "Refresh")
            static let signIn = tr("用邮箱登录 / 注册", "Sign in / Sign up with Email")
            static let pump = SettingsOffMainChild.pump, say = SettingsOffMainChild.say

            static var hasKey: Bool { APIKeys.keychain.attributes(Provider.hosted.rawValue) != nil }

            static func read(_ node: NSObject, _ key: String) -> Any? {
                node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
            }

            static func nodes(_ node: NSObject, _ depth: Int = 0) -> [NSObject] {
                guard depth < 60 else { return [] }
                return [node] + ((read(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth + 1) }
            }

            static func words(_ node: NSObject) -> [String] {
                ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { read(node, $0) as? String }
            }

            static func buttons(_ window: NSWindow, _ title: String) -> [NSObject] {
                nodes(window).filter { read($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue && words($0).contains(title) }
            }

            static func press(_ window: NSWindow) -> Bool {
                guard let button = buttons(window, signOut).first else { return false }
                _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
                return true
            }

            static func show(_ model: SettingsModel, cloud: Bool) -> NSWindow {
                let size = NSSize(width: 640, height: 480)
                let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless],
                                      backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.alphaValue = 0
                window.contentView = NSHostingView(rootView: SignOutPlace(model: model, cloud: cloud).frame(width: size.width, height: size.height))
                window.contentView?.layoutSubtreeIfNeeded()
                pump(0.3)
                return window
            }

            static func begin(_ model: SettingsModel, cloud: Bool = true, signedIn: Bool = true, reachable: Bool, status: Int = 200,
                              delay: TimeInterval = 0) -> NSWindow {
                CloudWire.set(reachable: reachable, status: status, delay: delay)
                try? APIKeys.remove(.hosted)
                if signedIn { try? APIKeys.save("v1.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.EXAMPLE", for: .hosted) }
                model.account = nil
                model.reopened()
                model.config.ai = .provider(cloud ? .hosted : .apple)
                model.refreshKeys()
                let deadline = Date().addingTimeInterval(10)
                repeat { pump(0.1) } while model.keyState(.hosted).isSet != signedIn && Date() < deadline
                model.refreshAccount()
                pump(delay > 0 ? 0.3 : 1)
                return show(model, cloud: cloud)
            }

            static func counts(_ window: NSWindow) -> String {
                "signOut=\(buttons(window, signOut).count) signIn=\(buttons(window, signIn).count)"
            }

            static func shows(_ window: NSWindow, _ text: String?) -> Bool {
                text.map { nodes(window).flatMap(words).contains($0) } ?? false
            }

            static func refused(_ model: SettingsModel, _ place: String, cloud: Bool) {
                let window = begin(model, cloud: cloud, reachable: true), keychain = APIKeys.keychain
                let before = model.accountError != nil
                APIKeys.keychain.delete = { _ in .failed(-25293) }
                let pressed = press(window)
                pump(1)
                say("REFUSED \(place) pressed=\(pressed) key=\(hasKey) account=\(model.account != nil) \(counts(window)) "
                    + "before=\(before) error=\(shows(window, model.accountError))")
                APIKeys.keychain = keychain
                window.close()
            }

            static func atOnce(_ model: SettingsModel) {
                let lookup = AIConfigSession.keySource
                for ended in [false, true] {
                    let window = ended ? begin(model, reachable: true, status: 401, delay: 1) : begin(model, reachable: false)
                    let looking = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
                    AIConfigSession.keySource = { provider in
                        guard provider == .hosted else { return lookup(provider) }
                        looking.signal()
                        done.wait()
                        done.signal()
                        return lookup(provider)
                    }
                    if !ended { _ = press(window) }
                    pump(ended ? 1.5 : 0.5)
                    let waits = looking.wait(timeout: .now()) == .success
                    say("ATONCE \(ended ? "ended" : "signOut") looking=\(waits) key=\(hasKey) \(counts(window))")
                    AIConfigSession.keySource = lookup
                    done.signal()
                    pump(0.5)
                    window.close()
                }
            }

            static func lateKey() {
                CloudWire.set(reachable: true, status: 401)
                try? APIKeys.save("v1.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.EXAMPLE", for: .hosted)
                let lookup = AIConfigSession.keySource, model = SettingsModel(configURL: Config.defaultURL)
                let looking = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
                AIConfigSession.keySource = { provider in
                    let found = lookup(provider)
                    guard provider == .hosted else { return found }
                    looking.signal()
                    done.wait()
                    done.signal()
                    return found
                }
                model.refreshKeys()
                pump(0.5)
                let waits = looking.wait(timeout: .now()) == .success
                AIConfigSession.keySource = lookup
                model.refreshAccount()
                pump(1)
                done.signal()
                pump(1)
                let window = show(model, cloud: true)
                say("LATEKEY looking=\(waits) key=\(hasKey) \(counts(window))")
                window.close()
            }

            static func signOutWorks(_ window: NSWindow) -> Bool {
                buttons(window, signOut).contains { read($0, "isAccessibilityEnabled") as? Bool == true }
            }

            static func underWay(_ model: SettingsModel) {
                let window = begin(model, reachable: false)
                model.signIn(.email)
                pump(0.5)
                let during = signOutWorks(window)
                SignInPage.end(.cancelled)
                pump(0.5)
                say("UNDERWAY during=\(during) after=\(signOutWorks(window)) key=\(hasKey)")
                window.close()
            }

            static func failedSignIn(_ model: SettingsModel) {
                let window = begin(model, reachable: true, delay: 3)
                let asked = CloudWire.now.asked == 1 && model.account == nil && model.accountError == nil
                model.signIn(.email)
                model.refreshAccount()
                pump(0.3)
                SignInPage.end(.browserFailed)
                pump(0.5)
                let error = model.accountError
                pump(4)
                say("FAILED asked=\(asked) first=\(error != nil) later=\(error != nil && model.accountError == error)")
                window.close()
            }

            static func signInAgain(_ model: SettingsModel) {
                URLProtocol.unregisterClass(CloudWire.self)
                SignInPage.standIn()
                URLProtocol.registerClass(CloudWire.self)
                underWay(model)
                failedSignIn(model)
                for (answer, reachable) in [("unreachable", false), ("answered", true)] {
                    let window = begin(model, reachable: reachable, delay: 3), opened = SignInPage.opened
                    let asked = CloudWire.now.asked == 1 && model.account == nil && model.accountError == nil
                    model.signIn(.email)
                    pump(0.3)
                    SignInPage.end(.success)
                    pump(5)
                    say("AGAIN \(answer) asked=\(asked) opened=\(SignInPage.opened - opened) "
                        + "email=\(model.account?.email ?? "none") error=\(model.accountError != nil)")
                    window.close()
                }
            }

            static func run(_ model: SettingsModel) {
                _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
                URLProtocol.registerClass(CloudWire.self)
                for (place, cloud) in [("cloud", true), ("autocomplete", false)] {
                    let window = begin(model, cloud: cloud, reachable: false)
                    say("UNREACHABLE \(place) account=\(model.account != nil) key=\(hasKey) \(counts(window))")
                    say("OFFERED \(place) error=\(shows(window, model.accountError)) refresh=\(buttons(window, refresh).count)")
                    let pressed = press(window)
                    pump(1)
                    say("PRESSED \(place) pressed=\(pressed) key=\(hasKey) signOut=\(buttons(window, signOut).count) error=\(model.accountError != nil)")
                    window.close()
                }
                for (answer, reachable) in [("unreachable", false), ("answered", true)] {
                    let window = begin(model, reachable: reachable, delay: 2)
                    let asked = CloudWire.now.asked == 1 && model.account == nil && model.accountError == nil
                    _ = press(window)
                    pump(3)
                    say("MEANWHILE \(answer) asked=\(asked) key=\(hasKey) account=\(model.account != nil) error=\(model.accountError != nil) \(counts(window))")
                    window.close()
                }
                for (place, cloud) in [("cloud", true), ("autocomplete", false)] { refused(model, place, cloud: cloud) }
                var window = begin(model, reachable: true)
                say("REACHABLE email=\(shows(window, "someone@example.com")) \(counts(window))")
                window.close()
                window = begin(model, signedIn: false, reachable: true)
                say("NOBODY \(counts(window))")
                window.close()
                atOnce(model)
                lateKey()
                signInAgain(model)
                AutocompleteSwitch.cloudState = { Autocomplete.CloudState(signedOut: true) }
                for known in [false, true] {
                    window = begin(model, reachable: known)
                    say("ENDED account=\(model.account != nil) key=\(hasKey) \(counts(window))")
                    window.close()
                }
            }
        }
        """#
}
