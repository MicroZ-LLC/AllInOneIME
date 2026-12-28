enum SettingsCodePageHarness {
    static let swift = #"""

import CryptoKit

final class CodingShelf: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var files: [String: Data] = [:]
    nonisolated(unsafe) private static var waiting: [(request: CodingShelf, loop: CFRunLoop)] = []

    static func pack(_ language: String, _ title: String) throws -> Data {
        let snippet = ["trigger": "fn", "body": "fn $0", "title": "fn"]
        let object: [String: Any] = ["language": language, "title": title, "version": "1.0.0", "keywords": (1000..<1600).map { "word\($0)" },
                                     "builtins": ["len"], "snippets": [snippet]]
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    @MainActor
    static func library(offering language: String, _ title: String) throws -> CodingPackLibrary {
        let key = Curve25519.Signing.PrivateKey(), data = try pack(language, title)
        let sha256 = CryptoKit.SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let entry: [String: Any] = ["language": language, "title": title, "version": "1.0.0", "url": language + ".json", "sha256": sha256,
                                    "size": data.count]
        let index = try JSONSerialization.data(withJSONObject: ["schema": 1, "packs": [entry]], options: [.sortedKeys])
        let signature = Data(try key.signature(for: index).base64EncodedString().utf8)
        lock.withLock { files = ["coding-packs.json": index, "coding-packs.json.sig": signature, language + ".json": data] }
        guard let base = URL(string: "https://packs.test/") else { throw URLError(.badURL) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CodingShelf.self]
        return CodingPackLibrary(baseURL: base, publicKey: key.publicKey.rawRepresentation, configuration: configuration,
                                 store: SuggestionsShared.packs)
    }

    static func end(whole: Bool) {
        let ready = lock.withLock { () -> [(request: CodingShelf, loop: CFRunLoop)] in
            defer { waiting = [] }
            return waiting
        }
        for one in ready {
            CFRunLoopPerformBlock(one.loop, CFRunLoopMode.defaultMode.rawValue) { one.request.end(whole: whole) }
            CFRunLoopWakeUp(one.loop)
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let data = Self.lock.withLock({ Self.files[url.lastPathComponent] }),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json", "Content-Length": "\(data.count)"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        guard !url.lastPathComponent.hasPrefix("coding-packs"), let loop = CFRunLoopGetCurrent() else {
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        Self.lock.withLock { Self.waiting.append((self, loop)) }
        client?.urlProtocol(self, didLoad: Data(data.prefix((data.count + 1) / 2)))
    }

    override func stopLoading() { Self.lock.withLock { Self.waiting.removeAll { $0.request === self } } }

    private func end(whole: Bool) {
        guard whole, let name = request.url?.lastPathComponent, let data = Self.lock.withLock({ Self.files[name] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        client?.urlProtocol(self, didLoad: Data(data.suffix(data.count / 2)))
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension NamesChild {
    static func wait(_ seconds: TimeInterval = 10, until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !done(), Date() < deadline { pump() }
    }

    static func codingPopUp(_ window: NSWindow) -> NSPopUpButton? {
        (window.contentView.map(views) ?? []).compactMap { $0 as? NSPopUpButton }.first { button in
            titles(button.menu).contains("Python")
        }
    }

    static func codingPickers(_ window: NSWindow) -> [NSObject] {
        everything(window).filter { node in
            [NSAccessibility.Role.popUpButton, .menuButton].contains { $0 == role(node) } && words(node).contains { ["Python", "Go"].contains($0) }
        }
    }

    static func codingChoice(_ window: NSWindow) -> String {
        codingPopUp(window)?.titleOfSelectedItem
            ?? codingPickers(window).first.flatMap { node in words(node).first { ["Python", "Go"].contains($0) } } ?? "no picker"
    }

    static func chooseGo(in window: NSWindow) {
        func isPicked() -> Bool { CodingPackManager.shared.picked == "go" }
        if let menu = codingPopUp(window)?.menu, let index = menu.items.firstIndex(where: { $0.title.hasPrefix("Go") }) {
            menu.performActionForItem(at: index)
            wait(2) { isPicked() }
        }
        guard !isPicked(), let picker = codingPickers(window).first ?? codingPopUp(window) else { return }
        let opens = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            MainActor.assumeIsolated {
                guard let menu = note.object as? NSMenu else { return }
                let choose = Timer(timeInterval: 0.3, repeats: false) { _ in
                    MainActor.assumeIsolated {
                        menu.cancelTracking()
                        if let index = menu.items.firstIndex(where: { $0.title.hasPrefix("Go") }) { menu.performActionForItem(at: index) }
                    }
                }
                RunLoop.main.add(choose, forMode: .common)
            }
        }
        defer { NotificationCenter.default.removeObserver(opens) }
        _ = picker.perform(NSSelectorFromString("accessibilityPerformPress"))
        wait(3) { isPicked() }
    }

    static func tellCode(_ place: String, _ model: SettingsModel, _ window: NSWindow) {
        _ = settled(window)
        inOrder("code.\(place).chosen", [model.config.codingLanguage ?? "none", codingChoice(window)])
        inOrder("code.\(place).shown", everything(window).flatMap { node -> [String] in
            guard let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty, let role = role(node) else { return [] }
            let start = role.rawValue + "\u{1F}" + String(Int(frame.midY)) + "\u{1F}"
            let words = words(node).filter { !$0.isEmpty }
            return role == .progressIndicator ? [start + "progress"] : words.map { start + $0 }
        })
    }

    static func isHalfway() -> Bool {
        if case let .downloading(share)? = CodingPackManager.shared.states["go"] { return share > 0 }
        return false
    }

    static func hasFailed() -> Bool {
        if case .failed? = CodingPackManager.shared.states["go"] { return true }
        return false
    }

    static func download(_ way: String) {
        let model = everySetting(.provider(.anthropic)), packs = CodingPackManager.shared
        let window = window(SettingsView(model: model, page: .language, inputTab: .code, assistant: AssistantModel()), visible: true)
        tellCode("\(way).before", model, window)
        chooseGo(in: window)
        wait { isHalfway() }
        tellCode("\(way).during", model, window)
        switch way {
        case "whole":
            CodingShelf.end(whole: true)
            wait { model.config.codingLanguage == "go" }
        case "cancelled":
            press(language == "en" ? "Cancel" : "取消", in: window, then: "code.cancelled.pressed")
            wait { !packs.isDownloading("go") }
        default:
            CodingShelf.end(whole: false)
            wait { hasFailed() }
        }
        tellCode("\(way).after", model, window)
        if way == "broken" {
            press(language == "en" ? "Retry" : "重试", in: window, then: "code.broken.pressed")
            wait { isHalfway() }
            tellCode("broken.retrying", model, window)
            CodingShelf.end(whole: true)
            wait { model.config.codingLanguage == "go" }
            tellCode("broken.retried", model, window)
        }
        close(window)
        packs.cancel("go")
        packs.remove("go")
    }

    static func foundCode() {
        let title = language == "en" ? "Code" : "代码"
        for (name, coding) in [("input", "python"), ("noInput", nil)] as [(String, String?)] {
            for (size, height) in [("tall", 1600), ("small", 480)] as [(String, CGFloat)] {
                let model = everySetting(.provider(.anthropic))
                model.config.codingLanguage = coding
                let window = window(SettingsView(model: model, page: .general, assistant: AssistantModel(), query: title),
                                    NSSize(width: 900, height: height), visible: true)
                _ = settled(window)
                tellRing("code.\(name).\(size).before", window)
                press(spoken(title, in: window).first ?? title, in: window, then: "code.\(name).\(size).page")
                tellRing("code.\(name).\(size)", window)
                close(window)
            }
        }
    }

    static func codePage() {
        let packs = CodingPackManager.shared, kept = packs.library
        do {
            _ = try SuggestionsShared.packs.keep(CodingShelf.pack("python", "Python"), language: "python")
            packs.library = try CodingShelf.library(offering: "go", "Go")
        } catch { stop("no coding packs: \(error)") }
        SuggestionsShared.packsChanged()
        packs.reload()
        for way in ["whole", "broken", "cancelled"] { download(way) }
        foundCode()
        packs.library = kept
        packs.remove("python")
    }
}

"""#
}
