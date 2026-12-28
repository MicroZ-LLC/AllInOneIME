enum CloudAutocompleteSignInHarness {
    static let swift = CloudAutocompletePlacesHarness.places + standIns + flows + CloudAutocompleteBlockHarness.swift + start

    static let standIns = #"""

import AuthenticationServices

final class SignInWire: URLProtocol {
    nonisolated(unsafe) static var asked: [String] = []
    nonisolated(unsafe) static var refuses: String?
    static let account = #"{"token":"test-session-not-a-real-one","email":"a@example.org","freeLimit":20,"freeRemaining":3,"credits":0,"plan":"free"}"#

    override static func canInit(with request: URLRequest) -> Bool { ["http", "https"].contains(request.url?.scheme ?? "") }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let known = ["/oauth2/token": #"{"id_token":"test-id-not-a-real-one"}"#, "/login": Self.account, "/me": Self.account]
        let body = known[url.path] ?? "{}", works = known[url.path] != nil && Self.refuses != url.path
        DispatchQueue.main.async { Self.asked.append(url.path) }
        guard let response = HTTPURLResponse(url: url, statusCode: works ? 200 : 500, httpVersion: "HTTP/1.1", headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((works ? body : "{}").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
enum SignInPage {
    typealias Done = @convention(block) (NSURL?, NSError?) -> Void
    typealias Begin = @convention(c) (AnyObject, Selector, NSURL, NSString?, @escaping Done) -> AnyObject

    static var made: [(state: String, done: Done)] = []
    static var opened = 0
    static var opens = true

    static func standIn() {
        let kind: AnyClass = ASWebAuthenticationSession.self
        let begin = NSSelectorFromString("initWithURL:callbackURLScheme:completionHandler:")
        guard let beginning = class_getInstanceMethod(kind, begin), let starting = class_getInstanceMethod(kind, NSSelectorFromString("start")),
              let cancelling = class_getInstanceMethod(kind, NSSelectorFromString("cancel")) else { stop("no sign-in page to stand in for") }
        let original = unsafeBitCast(method_getImplementation(beginning), to: Begin.self)
        let made: @convention(block) (AnyObject, NSURL, NSString?, @escaping Done) -> AnyObject = { session, url, scheme, done in
            MainActor.assumeIsolated {
                let items = URLComponents(url: url as URL, resolvingAgainstBaseURL: false)?.queryItems ?? []
                Self.made.append((items.first { $0.name == "state" }?.value ?? "", done))
            }
            return original(session, begin, url, scheme, done)
        }
        let start: @convention(block) (AnyObject) -> Bool = { _ in
            MainActor.assumeIsolated {
                Self.opened += 1
                return Self.opens
            }
        }
        let cancel: @convention(block) (AnyObject) -> Void = { _ in }
        method_setImplementation(beginning, imp_implementationWithBlock(made))
        method_setImplementation(starting, imp_implementationWithBlock(start))
        method_setImplementation(cancelling, imp_implementationWithBlock(cancel))
        guard URLProtocol.registerClass(SignInWire.self) else { stop("the network isn't stood in for") }
    }

    static func end(_ end: End) {
        guard let last = made.last else { return }
        func answer(_ state: String) -> NSURL? { NSURL(string: "allinoneime://auth?state=\(state)&code=test-code") }
        switch end {
        case .success, .tokenRefused, .loginRefused: last.done(answer(last.state), nil)
        case .anotherState: last.done(answer("another"), nil)
        case .cancelled: last.done(nil, ASWebAuthenticationSessionError(.canceledLogin) as NSError)
        case .browserFailed: last.done(nil, ASWebAuthenticationSessionError(.presentationContextInvalid) as NSError)
        case .notOpened: break
        }
    }

    enum End: String, CaseIterable { case success, cancelled, browserFailed, anotherState, tokenRefused, loginRefused, notOpened }
}

"""#

    static let flows = #"""

@MainActor
final class Shown {
    let window: NSWindow

    init(_ view: some View, _ size: NSSize) {
        window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func nodes(_ node: NSObject, _ depth: Int = 0) -> [NSObject] {
        guard depth < 60 else { return [] }
        return [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth + 1) }
    }

    static func words(_ node: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { ax(node, $0) as? String }.filter { !$0.isEmpty }
    }

    var words: [String] { Self.nodes(window).flatMap(Self.words) }

    func buttons(_ label: String) -> [NSObject] {
        Self.nodes(window).filter { Self.ax($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue && Self.words($0).contains(label) }
    }

    var toggle: NSSwitch? { window.contentView.map(PlacesChild.views)?.lazy.compactMap { $0 as? NSSwitch }.first }

    var state: String { toggle.map { "\($0.state == .on) \($0.isEnabled)" } ?? "no switch" }

    func clickSwitch() -> Bool {
        guard let toggle, toggle.isEnabled else { return false }
        toggle.performClick(nil)
        return true
    }

    func press(_ label: String) -> Bool {
        guard let button = buttons(label).first, Self.ax(button, "accessibilityEnabled") as? Bool != false else { return false }
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
        return true
    }

    func close() {
        window.contentView = nil
        window.close()
    }
}

struct WatchedSection: View {
    @ObservedObject var model: SettingsModel
    var body: some View { Form { SettingsView(model: model, page: .autocomplete).autocompleteSection }.formStyle(.grouped) }
}

@MainActor
struct Surface {
    var control: () -> String = { "" }
    var click: () -> Bool
    var close: () -> Void = {}
}

@MainActor
enum SignInChild {
    static let signInWord = "Sign In…", settingsWord = "Sign in / Sign up with Email"
    static let answer = #"{"changes":[{"key":"autocomplete","value":true}]}"#
    static var controller: AllInOneIMEInputController!
    static var openedByTheSwitch = 0, keyFields = 0

    static func menuItem(_ matches: (NSMenuItem) -> Bool) -> NSMenuItem? {
        controller.addingAutocomplete(to: NSMenu()).items.first(where: matches)
    }

    static func choose(_ item: NSMenuItem?) -> Bool {
        guard let item, item.isEnabled, let action = item.action, let target = item.target as? NSObject else { return false }
        _ = target.perform(action, with: item)
        return true
    }

    static func card(_ click: @escaping (Shown) -> Bool) -> Surface {
        let panel = FloatingPanel(sources: .live)
        panel.setAutocomplete(nil)
        let shown = Shown(AutocompleteWidget(panel: panel), NSSize(width: FloatingPanelView.narrowColumn, height: 220))
        AutocompleteSwitch.foundAnother = { panel.setAutocomplete(nil) }
        return Surface(control: { shown.state }, click: { click(shown) }, close: {
            shown.close()
            AutocompleteSwitch.foundAnother = {}
        })
    }

    static func settings(_ model: SettingsModel, _ click: @escaping (Shown) -> Bool) -> Surface {
        let shown = Shown(WatchedSection(model: model), NSSize(width: 600, height: 400))
        return Surface(control: { shown.state }, click: { click(shown) }, close: { shown.close() })
    }

    static func search(_ signedIn: Bool) -> Surface {
        AIConfigSession.service = AIConfigService(client: ChatClient(apple: CannedGuidedModel(answer)))
        AIConfigSession.testConnection = { _ in (true, "") }
        AIConfigSession.openKeyField = { _ in keyFields += 1 }
        AIConfigSession.environment = { typed in AIConfig.Environment(hasKey: { $0 == .hosted && signedIn }, chinese: false, typedText: typed) }
        let assistant = AssistantModel()
        return Surface(click: {
            assistant.request = "turn on autocomplete"
            assistant.sendRequest()
            PlacesChild.pump(10) { assistant.preview != nil || assistant.message != nil }
            guard assistant.preview != nil else { return false }
            assistant.apply()
            return true
        })
    }

    static func surface(_ name: String, _ model: SettingsModel, signedIn: Bool) -> Surface {
        switch name {
        case "menuSwitch":
            let title = "Autocomplete (Beta)"
            return Surface(control: { menuItem { $0.title.hasPrefix(title) }.map { "\($0.state == .on) \($0.isEnabled)" } ?? "no item" },
                           click: { choose(menuItem { $0.title.hasPrefix(title) }) })
        case "menuLine": return Surface(click: { choose(menuItem { $0.title == signInWord }) })
        case "cardSwitch": return card { $0.clickSwitch() }
        case "cardButton": return card { $0.press(signInWord) }
        case "settingsSwitch": return settings(model) { $0.clickSwitch() }
        case "settingsButton": return settings(model) { $0.press(settingsWord) }
        case "search": return search(signedIn)
        case "accountCard": return Surface(click: { model.signIn(.email); return true })
        default: stop("no surface \(name)")
        }
    }

    static var file: Data { (try? Data(contentsOf: Config.defaultURL)) ?? Data() }
    static var saved: Config {
        guard let config = try? Config.load(from: Config.defaultURL) else { stop("no config") }
        return config
    }
    static var now: AutocompleteSwitch.Shown { AutocompleteSwitch.shown(LiveConfig.current) }

    static func begin(_ place: Place, _ language: String = "en") -> SettingsModel {
        speak(language)
        PlacesChild.sign(in: place.signedIn)
        AutocompleteSwitch.cloudState = { place.cloud }
        let config = PlacesChild.write(place, language)
        let model = SettingsModel(configURL: Config.defaultURL)
        model.refreshKeys()
        AutocompleteSwitch.openSignIn = {
            openedByTheSwitch += 1
            model.signInAtTheSwitch()
        }
        let expected = Autocomplete.switchState(config, signedIn: place.signedIn, cloud: place.cloud)
        PlacesChild.pump(8) { model.autocompleteState.reason == expected.reason && now.available && now.reason == expected.reason && now.on == expected.on }
        return model
    }

    static func tell(_ key: String, _ surface: Surface) {
        emit("\(key).saved", "\(saved.autocomplete) \(saved.cloudAutocompleteAllowed)")
        emit("\(key).shown", "\(now.on)")
        emit("\(key).control", surface.control())
        emit("\(key).ai", "\(saved.provider.rawValue) \(saved.ai.agent != nil)")
    }

    static func signIn(_ key: String, _ surface: Surface, _ model: SettingsModel, _ end: SignInPage.End, meanwhile: () -> Void = {}) {
        let (opened, before) = (SignInPage.opened, file)
        SignInPage.opens = end != .notOpened
        SignInWire.refuses = end == .tokenRefused ? "/oauth2/token" : end == .loginRefused ? "/login" : nil
        emit("\(key).clicked", "\(surface.click())")
        PlacesChild.pump(3) { SignInPage.opened > opened }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        emit("\(key).opened", "\(SignInPage.opened - opened)")
        emit("\(key).during.untouched", "\(file == before)")
        tell(key + ".during", surface)
        guard SignInPage.opened > opened else { return }
        meanwhile()
        SignInPage.end(end)
        PlacesChild.pump(8) { !model.accountBusy }
        PlacesChild.pump(end == .success ? 2 : 0.5) { end == .success && now.on }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        emit("\(key).after.untouched", "\(file == before)")
        emit("\(key).after.said", "\(model.accountError != nil)")
        emit("\(key).after.error", model.accountError ?? "")
        emit("\(key).after.page", PlacesChild.page(model).joined(separator: "\u{1E}"))
        tell(key + ".after", surface)
    }

    static func flow(_ key: String, _ name: String, _ place: Place, _ end: SignInPage.End, meanwhile: () -> Void = {}) {
        let model = begin(place), surface = surface(name, model, signedIn: place.signedIn)
        signIn(key, surface, model, end, meanwhile: meanwhile)
        surface.close()
    }

    static func rows(_ language: String, _ name: String, _ place: Place) {
        let model = begin(place, language)
        DoctorSession.probe = { _ in
            var facts = Doctor.Facts()
            facts.config = saved
            facts.keySaved = [.hosted: place.signedIn]
            (facts.apple, facts.accessibility) = (.available, .granted)
            return facts
        }
        let assistant = AssistantModel()
        assistant.probe()
        PlacesChild.pump(5) { !assistant.findings.isEmpty && !assistant.checking }
        let shown = Shown(Form { ProblemBanners(assistant: assistant, page: .ai) }.formStyle(.grouped), NSSize(width: 700, height: 500))
        let word = language == "en" ? signInWord : "登录…"
        emit("rows.\(language).\(name)", "\(shown.buttons(word).count)")
        emit("rows.\(language).\(name).words", shown.words.joined(separator: "\u{1E}"))
        emit("rows.\(language).\(name).findings", "\(!assistant.findings.isEmpty)")
        shown.close()
        withExtendedLifetime(model) {}
    }

    static func signOut(_ name: String, _ place: Place) {
        let model = begin(place)
        let menu = surface("menuSwitch", model, signedIn: true), card = surface("cardSwitch", model, signedIn: true)
        let settings = surface("settingsSwitch", model, signedIn: true)
        let all = [("menu", menu), ("card", card), ("settings", settings)]
        for (place, surface) in all { emit("signOut.\(name).before.\(place)", surface.control()) }
        model.signOut()
        PlacesChild.pump(5) { !now.on && now.reason == .signIn }
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        for (place, surface) in all { emit("signOut.\(name).after.\(place)", surface.control()) }
        emit("signOut.\(name).reason", "\(now.reason == .signIn)")
        signIn("signOut.\(name).again", surface("accountCard", model, signedIn: false), model, .success)
        for (_, surface) in all { surface.close() }
    }

    static func usedUp() {
        _ = begin(Place(name: "", usedUp: true))
        let before = file
        emit("usedUp.today", "\(now.on) \(now.reason == .usedUp)")
        AutocompleteSwitch.cloudState = { Autocomplete.CloudState() }
        emit("usedUp.tomorrow", "\(now.on) \(now.reason == nil) \(file == before)")
    }

    static func run() {
        guard let input = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { stop("no input controller") }
        controller = input
        SignInPage.standIn()
        AutocompleteSwitch.foundAnother = {}
        Platform.current.machineID = PlacesChild.mac
        Platform.current.secrets = .inMemory()
        AIConfigSession.testConnection = { _ in (true, "") }
        AIConfigSession.openKeyField = { _ in keyFields += 1 }
        DoctorSession.probe = { _ in Doctor.Facts() }

        let off = Place(name: "", on: false, agreed: false, signedIn: false), present = Place(name: "", agreed: false, signedIn: false)
        let ended = Place(name: "", signedIn: false)
        let others = [("cli", Provider.bedrock, true), ("bedrock", .bedrock, false), ("apple", .apple, false)]
        for name in ["menuSwitch", "menuLine", "cardSwitch", "cardButton", "settingsSwitch", "settingsButton", "search"] {
            flow("\(name).off.success", name, off, .success)
            flow("\(name).off.cancelled", name, off, .cancelled)
            for (ai, provider, cli) in others {
                flow("\(name).\(ai).success", name, Place(name: "", provider: provider, on: false, agreed: false, signedIn: false, cli: cli), .success)
            }
            flow("\(name).present.success", name, present, .success)
        }
        for end in SignInPage.End.allCases where ![.success, .cancelled].contains(end) {
            for name in ["menuSwitch", "settingsSwitch"] { flow("\(name).off.\(end.rawValue)", name, off, end) }
        }
        flow("settingsSwitch.meanwhile.success", "settingsSwitch", off, .success) {
            do { _ = try Config.change { $0.maxTokens = 777 } } catch { stop("no change: \(error)") }
        }
        emit("meanwhile.kept", "\(saved.maxTokens == 777)")
        for (name, place) in [("off", off), ("present", present), ("ended", ended)] { flow("accountCard.\(name).success", "accountCard", place, .success) }

        for name in ["menuSwitch", "settingsSwitch"] {
            for end in [SignInPage.End.cancelled, .loginRefused] {
                let model = begin(off), first = surface(name, model, signedIn: false)
                signIn("\(name).then.\(end.rawValue)", first, model, end)
                signIn("\(name).then.\(end.rawValue).elsewhere", surface("accountCard", model, signedIn: false), model, .success)
                first.close()
            }
        }

        let opened = SignInPage.opened
        for name in ["menuSwitch", "cardSwitch", "settingsSwitch", "search"] {
            for (ai, provider, cli) in [("cloud", .hosted, false)] + others {
                for before in [true, false] {
                    let key = "oneClick.\(name).\(ai).\(before ? "again" : "off")"
                    let place = Place(name: "", provider: provider, on: before, agreed: false, cli: cli)
                    let model = begin(place), surface = surface(name, model, signedIn: true)
                    emit("\(key).before", "\(now.on) \(now.reason == .turnOnAgain)")
                    emit("\(key).clicked", "\(surface.click())")
                    PlacesChild.pump(3) { now.on }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
                    tell("\(key).after", surface)
                    surface.close()
                }
            }
        }
        emit("oneClick.opened", "\(SignInPage.opened - opened)")

        signOut("on", Place(name: ""))
        for (ai, provider, cli) in others { signOut(ai, Place(name: "", provider: provider, cli: cli)) }
        usedUp()
        for language in ["en", "zh-Hans"] {
            for (name, place) in [("signedOut", ended), ("offSignedOut", off), ("cliSignedOut", Place(name: "", provider: .bedrock, signedIn: false, cli: true)),
                                  ("bedrockSignedOut", Place(name: "", provider: .bedrock, signedIn: false)),
                                  ("notAgreed", Place(name: "", agreed: false)), ("on", Place(name: ""))] { rows(language, name, place) }
        }
        emit("wire", Set(SignInWire.asked).sorted().joined(separator: " "))
        emit("keyFields", "\(keyFields)")
    }
}

"""#

    static let start = #"""

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
    SignInChild.run()
    BlockChild.run()
}
fflush(stdout)
_exit(0)

"""#
}
