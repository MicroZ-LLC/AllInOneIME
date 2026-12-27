import AllInOneIMECore
import AppKit
import Carbon
import InputMethodKit
import os

final class HarnessTextClient: NSObject, IMKTextInput {
    let window: NSWindow
    let textView: NSTextView
    var bundleID = "com.allinoneime.selftest.harness"
    var emptyRangeOffset: CGFloat = 0

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 240, y: 360, width: 520, height: 44), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.title = "AllInOneIME self-test: autocomplete"
        window.isReleasedWhenClosed = false
        textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 520, height: 44))
        textView.font = NSFont.systemFont(ofSize: 15)
        textView.textContainerInset = NSSize(width: 10, height: 12)
        window.contentView = textView
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        super.init()
        window.orderFrontRegardless()
    }

    var text: String {
        get { textView.string }
        set {
            textView.string = newValue
            textView.setSelectedRange(NSRange(location: (newValue as NSString).length, length: 0))
        }
    }

    func close() { window.orderOut(nil) }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        textView.insertText(string as Any, replacementRange: replacementRange)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        textView.setMarkedText(string as Any, selectedRange: selectionRange, replacementRange: replacementRange)
    }

    func selectedRange() -> NSRange { textView.selectedRange() }
    func markedRange() -> NSRange { textView.markedRange() }

    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        textView.attributedSubstring(forProposedRange: range, actualRange: nil)
    }

    func length() -> Int { (textView.string as NSString).length }

    func characterIndex(
        for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
        inMarkedRange: UnsafeMutablePointer<ObjCBool>!
    ) -> Int { NSNotFound }

    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        lineRect?.pointee = lineRectangle
        return [NSAttributedString.Key.font: textView.font ?? NSFont.systemFont(ofSize: 15)]
    }

    var lineRectangle: NSRect {
        textView.firstRect(forCharacterRange: NSRange(location: textView.selectedRange().location, length: 0), actualRange: nil)
    }

    var baseline: CGFloat? {
        let index = textView.selectedRange().location - 1
        guard index >= 0 else { return nil }
        var point: NSPoint?
        if let manager = textView.textLayoutManager, let content = manager.textContentManager,
            let location = content.location(content.documentRange.location, offsetBy: index),
            let fragment = manager.textLayoutFragment(for: location)
        {
            let offset = content.offset(from: fragment.rangeInElement.location, to: location)
            if let line = fragment.textLineFragments.first(where: { $0.characterRange.contains(offset) }) ?? fragment.textLineFragments.last
            {
                let origin = fragment.layoutFragmentFrame.origin
                point = NSPoint(x: origin.x, y: origin.y + line.typographicBounds.minY + line.glyphOrigin.y)
            }
        } else if let manager = textView.layoutManager {
            let glyph = manager.glyphIndexForCharacter(at: index)
            let fragment = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            point = NSPoint(x: fragment.minX, y: fragment.minY + manager.location(forGlyphAt: glyph).y)
        }
        guard let point else { return nil }
        let inView = NSPoint(x: point.x + textView.textContainerOrigin.x, y: point.y + textView.textContainerOrigin.y)
        return window.convertPoint(toScreen: textView.convert(inView, to: nil)).y
    }

    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { bundleID }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "allinoneime-selftest-harness" }

    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! {
        (textView.string as NSString).substring(with: range)
    }

    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        let rect = textView.firstRect(forCharacterRange: aRange, actualRange: actualRange)
        return aRange.length == 0 ? rect.offsetBy(dx: 0, dy: emptyRangeOffset) : rect
    }
}

final class AutocompleteStubModel: AppleModelBackend, @unchecked Sendable {
    let availability = AppleModelAvailability.appleIntelligenceNotEnabled
    let contextSize = 4096
    let supportedLanguages: Set<String> = ["en"]

    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> { AsyncThrowingStream { $0.finish() } }
}

final class AutocompleteStubCloud: URLProtocol, @unchecked Sendable {
    private static let bodies = OSAllocatedUnfairLock(initialState: [String]())
    static var sent: [String] { bodies.withLock { $0 } }
    static var prompts: [String] { sent.map(message) }

    static let answers: [(ending: String, answer: String)] = [
        ("Hello wor", "ld, how are you? I hope"), ("you? Se", "e you soon. Bye"), ("you? See yo", "u soon. Bye"), ("你好", "，今天怎么样？还好吗"),
        ("et me know", " when you are free. Thanks"),
    ]

    static func message(of body: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
            let content = (object["messages"] as? [[String: Any]])?.last?["content"] as? [[String: Any]]
        else { return "" }
        return content.compactMap { $0["text"] as? String }.joined()
    }

    static func converter(_ loadConfig: @escaping @Sendable () throws -> Config) -> Converter {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AutocompleteStubCloud.self]
        return Converter(
            client: BedrockClient(session: URLSession(configuration: configuration)), loadConfig: loadConfig,
            loadCredentials: { _ in throw ProviderError.missingKey(.anthropic) }, loadKey: { _, _ in "test-session-not-a-real-one" },
            loadJargon: { _ in [] }, appleModel: AutocompleteStubModel())
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if body.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            while true {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                body.append(buffer, count: n)
            }
            stream.close()
        }
        guard let url = request.url,
            let http = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream"])
        else { return }
        if url.path == HostedService.Path.complete.rawValue {
            let sent = String(decoding: body, as: UTF8.self)
            Self.bodies.withLock { $0.append(sent) }
        }
        let before = Self.message(of: String(decoding: body, as: UTF8.self)).components(separatedBy: "</before>").first ?? ""
        let answer = Self.answers.first { before.hasSuffix($0.ending) }?.answer ?? " and more."
        let text = (try? JSONSerialization.data(withJSONObject: ["text": answer])) ?? Data()
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(
            self, didLoad: Data(("data: " + String(decoding: text, as: UTF8.self) + "\n\n" + #"data: {"stop":"end_turn"}"# + "\n\n").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension SelfTest {
    @discardableResult
    static func harnessKey(
        _ c: AllInOneIMEInputController, _ h: HarnessTextClient, _ characters: String, code: UInt16,
        flags: NSEvent.ModifierFlags = []
    ) -> Bool {
        let handled = c.handle(event(characters, code: code, flags: flags), client: h)
        guard !handled, flags.isDisjoint(with: [.command, .control]) else { return handled }
        if code == VirtualKey.tab {
            if flags.isDisjoint(with: [.shift, .option]) { h.insertText("\t", replacementRange: h.selectedRange()) }
        } else if let scalar = characters.unicodeScalars.first, scalar.value >= 0x20, scalar.value != 0x7F,
            !(0xF700...0xF8FF).contains(scalar.value)
        {
            h.insertText(characters, replacementRange: h.selectedRange())
        }
        return handled
    }

    static func harnessType(_ text: String, _ c: AllInOneIMEInputController, _ h: HarnessTextClient) {
        for character in text {
            let lower = Character(character.lowercased())
            let shifted = character.isUppercase || "?!@".contains(character)
            let code = keyCodes[lower] ?? (character == "?" ? 0x2C : character == "." ? 0x2F : 0)
            harnessKey(c, h, String(character), code: code, flags: shifted ? .shift : [])
        }
    }

    static func testAutocomplete(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("autocomplete: the switch (input menu, menu bar panel)")
        let configFile = try? Data(contentsOf: Config.defaultURL)
        let store = AutocompleteSwitch.store
        defer { if let configFile { try? configFile.write(to: Config.defaultURL) } }
        let toggle = #selector(AllInOneIMEInputController.toggleAutocomplete(_:))
        func menuItem(_ action: Selector) -> NSMenuItem? { controller.menu()?.items.first { $0.action == action } }
        testAutocompleteSwitch(controller, toggle, menuItem)
        let stand = PanelStandIns()
        let panel = FloatingPanel(sources: stand.sources)
        panel.prepareWindow = { window in
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
        panel.checksOcclusion = false
        let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
        panel.show(below: CGRect(x: screen.maxX - 200, y: screen.maxY, width: 22, height: 24))
        panel.setAutocomplete(true)
        check(
            panel.autocomplete && stand.autocomplete && panel.autocompleteDestination.contains("AllInOneIME Cloud"),
            "the menu bar panel's switch turns it on, and says where the text goes (\(panel.autocompleteDestination))")
        panel.closeDropDown()

        section("autocomplete: a harness window, a stand-in for AllInOneIME Cloud", needs: .composing)
        let harness = HarnessTextClient()
        let model = AutocompleteStubCloud.self, first = model.prompts.count
        var now: TimeInterval = 1000
        let (settingsBefore, converterBefore, uptimeBefore, overrideBefore, secureBefore) = (
            settings, controller.services.converter,
            controller.services.uptime, controller.clientOverride, controller.services.secureInputActive
        )
        defer {
            harness.close()
            GhostOverlay.shared.hide()
            (settings, controller.services.converter, controller.services.uptime) = (settingsBefore, converterBefore, uptimeBefore)
            (controller.clientOverride, controller.services.secureInputActive) = (overrideBefore, secureBefore)
            (controller.passwordField, controller.fieldFrame) = (nil, nil)
            controller.activateServer(client)
            controller.applySettings()
            controller.composer.setInputMode(settings.defaultInput)
        }
        settings.turnAutocomplete(true)
        settings.typeOut = false
        settings.provider = .apple
        let modelSettings = settings
        controller.services.converter = AutocompleteStubCloud.converter { modelSettings }
        controller.services.uptime = { now }
        controller.services.secureInputActive = { false }
        controller.passwordField = { false }
        controller.fieldFrame = { nil }
        controller.clientOverride = harness
        controller.activateServer(harness)
        controller.applySettings()
        controller.composer.setInputMode(.english)
        func routed() { _ = pump(timeout: 0.3) { false } }
        func ghost(_ text: String?, within seconds: TimeInterval = 3) -> Bool {
            pump(timeout: seconds) { GhostOverlay.shared.text == text }
        }
        func settled() { _ = pump(timeout: 0.9) { false } }

        routed()
        harnessType("Hello wor", controller, harness)
        check(
            ghost("ld, how are you?"),
            "a pause after typing: the rest of the sentence after the caret (\(GhostOverlay.shared.text ?? "none"))")
        let caret = AllInOneIMEInputController.caretRect(harness) ?? .zero
        let frame = GhostOverlay.shared.frame
        let (baseline, ghostBaseline) = (harness.baseline ?? .nan, frame.minY + GhostOverlay.shared.ghost.baseline)
        check(
            caret != .zero && abs(frame.minX - caret.maxX - 1) < 1 && abs(ghostBaseline - baseline) < 1
                && GhostOverlay.shared.ghost.font == harness.textView.font,
            "drawn right after the caret, on its text's baseline, in its font (caret \(caret), baseline \(baseline), text \(frame), its baseline \(ghostBaseline))"
        )
        check(
            model.prompts.last == "<before>Hello wor</before>", "what was sent: the text before the caret (\(model.prompts.last ?? "none"))"
        )
        snapshotGhost(harness, to: snapshotDirectory.appendingPathComponent("autocomplete.png"))
        now += 0.5
        check(
            harnessKey(controller, harness, "\t", code: VirtualKey.tab) && harness.text == "Hello world, how are you?" && ghost(nil),
            "Tab puts it in (\(harness.text))")

        harnessType(" Se", controller, harness)
        check(ghost("e you soon."), "the next sentence (\(GhostOverlay.shared.text ?? "none"))")
        harnessType("e y", controller, harness)
        check(
            ghost("ou soon.") && model.prompts.count == first + 2,
            "typed along: the rest moves on, no request (\(GhostOverlay.shared.text ?? "none"))")
        check(
            harnessKey(controller, harness, "\u{1B}", code: VirtualKey.escape) && ghost(nil) && harness.text.hasSuffix("See y"),
            "Esc takes it down, the text as it was")
        harnessType("o", controller, harness)
        settled()
        check(
            GhostOverlay.shared.text == nil && model.prompts.count == first + 3,
            "Esc: not this one, not shown again typed on (\(GhostOverlay.shared.text ?? "none"), \(model.prompts.count - first) requests)")
        harnessType("u", controller, harness)
        check(ghost(" and more."), "another suggestion is (\(GhostOverlay.shared.text ?? "none"))")
        now += 0.5
        check(
            !harnessKey(controller, harness, "\t", code: VirtualKey.tab, flags: .shift) && ghost(nil),
            "⇧Tab goes to the app, the suggestion goes")
        harness.text = "Let me kno"
        harnessType("w", controller, harness)
        check(ghost(" when you are free."), "a suggestion for “Let me know” (\(GhostOverlay.shared.text ?? "none"))")
        check(
            !harnessKey(controller, harness, "\t", code: VirtualKey.tab) && ghost(nil) && harness.text == "Let me know\t",
            "a Tab right as it appears goes to the app (\(harness.text.debugDescription))")

        let arrow = { _ = harnessKey(controller, harness, "\u{F703}", code: 0x7C) }
        harness.text = "Hello wo"
        harness.emptyRangeOffset = 12
        harnessType("r", controller, harness)
        let caretLine = harness.lineRectangle
        check(
            ghost("ld, how are you?") && abs(GhostOverlay.shared.frame.minY - caretLine.minY) < 1
                && abs(GhostOverlay.shared.frame.minX - caretLine.maxX - 1) < 1,
            "the empty range's rect 12 pt above the line: drawn on the line (line \(caretLine), text \(GhostOverlay.shared.frame))")
        arrow()
        harness.text = "Hello wo"
        harness.emptyRangeOffset = 60
        harnessType("r", controller, harness)
        check(
            ghost("ld, how are you?") && abs(GhostOverlay.shared.frame.minY - caretLine.minY) < 1
                && abs(GhostOverlay.shared.frame.minX - caretLine.maxX - 1) < 1,
            "60 pt above, more than a line: still on the caret-narrow line (line \(caretLine), text \(GhostOverlay.shared.frame))")
        arrow()
        harness.emptyRangeOffset = 0

        let asked1 = model.prompts.count
        harness.text = "Hello wor and more"
        harness.textView.setSelectedRange(NSRange(location: 9, length: 0))
        harnessType("l", controller, harness)
        settled()
        check(model.prompts.count == asked1 && GhostOverlay.shared.text == nil, "nothing in the middle of a line")

        controller.composer.setInputMode(.chinese)
        harness.text = ""
        harnessType("nihao", controller, harness)
        settled()
        check(GhostOverlay.shared.text == nil, "nothing while pinyin is composed")
        harnessKey(controller, harness, " ", code: VirtualKey.space)
        check(harness.text == "你好" && ghost("，今天怎么样？"), "after 你好 goes in: ，今天怎么样？ (\(GhostOverlay.shared.text ?? "none"))")
        snapshotGhost(harness, to: snapshotDirectory.appendingPathComponent("autocomplete-zh.png"))
        harnessKey(controller, harness, ",", code: 0x2B)
        check(harness.text == "你好，" && ghost("今天怎么样？"), "typed along: ， (\(harness.text))")
        harnessType("jintian", controller, harness)
        check(ghost(nil), "held while 今天 is composed")
        harnessKey(controller, harness, " ", code: VirtualKey.space)
        check(harness.text == "你好，今天" && ghost("怎么样？"), "今天 in: its rest comes back (\(GhostOverlay.shared.text ?? "none"))")
        now += 0.5
        check(
            harnessKey(controller, harness, "\t", code: VirtualKey.tab) && harness.text == "你好，今天怎么样？", "Tab puts it in (\(harness.text))")
        controller.composer.setInputMode(.english)

        func nothing(_ what: String, refocus: Bool = true, prepare: () -> Void, restore: () -> Void) {
            prepare()
            if refocus { controller.activateServer(harness) }
            routed()
            harness.text = "Hello wor"
            let before = model.prompts.count
            harnessType("l", controller, harness)
            settled()
            check(model.prompts.count == before && GhostOverlay.shared.text == nil, "never \(what)")
            restore()
            controller.activateServer(harness)
        }
        nothing(
            "while secure input is on", prepare: { controller.services.secureInputActive = { true } },
            restore: { controller.services.secureInputActive = { false } })
        nothing(
            "in a password field Accessibility tells, secure input off", prepare: { controller.passwordField = { true } },
            restore: { controller.passwordField = { false } })
        nothing(
            "in a terminal", prepare: { harness.bundleID = "com.apple.Terminal" },
            restore: { harness.bundleID = "com.allinoneime.selftest.harness" })
        nothing(
            "in a password manager", prepare: { harness.bundleID = "com.1password.1password" },
            restore: { harness.bundleID = "com.allinoneime.selftest.harness" })
        nothing(
            "in a remote desktop", prepare: { harness.bundleID = "com.microsoft.rdc.macos" },
            restore: { harness.bundleID = "com.allinoneime.selftest.harness" })
        nothing(
            "in a code editor not set to always", prepare: { harness.bundleID = "com.microsoft.VSCode" },
            restore: { harness.bundleID = "com.allinoneime.selftest.harness" })
        nothing(
            "in an app with no AI", prepare: { settings.appProfiles = [harness.bundleID: AppProfile(noAI: true)] },
            restore: { settings.appProfiles = [:] })
        nothing(
            "in an app set to never", prepare: { settings.appProfiles = [harness.bundleID: AppProfile(autocomplete: false)] },
            restore: { settings.appProfiles = [:] })
        nothing("with the switch off", prepare: { settings.autocomplete = false }, restore: { settings.autocomplete = true })
        nothing(
            "while Translate as You Type is on", refocus: false,
            prepare: {
                settings.setOrder([OutputLanguage.english, .chinese])
                controller.perform(controller.composer.setTranslateMode(TranslateMode.Session(target: .chinese)), client: harness)
            }, restore: { controller.perform(controller.composer.setTranslateMode(nil), client: harness) })
        nothing(
            "in an app set to always with the switch off",
            prepare: {
                settings.turnAutocomplete(false)
                settings.appProfiles = [harness.bundleID: AppProfile(autocomplete: true)]
            },
            restore: {
                settings.turnAutocomplete(true)
                settings.appProfiles = [:]
            })

        if var file = try? Config.load() {
            file.turnAutocomplete(true)
            try? file.write()
        }
        controller.activateServer(harness)
        store.learn { learning in
            learning.restart()
            for _ in 0..<29 { _ = learning.record(false, in: "com.allinoneime.selftest.harness") }
        }
        routed()
        harness.text = "Hello wo"
        harnessType("r", controller, harness)
        check(ghost("ld, how are you?", within: 5), "a suggestion, the 30th in the app")
        harnessKey(controller, harness, "\u{1B}", code: VirtualKey.escape)
        check(
            store.stopped(in: "com.allinoneime.selftest.harness")
                && controller.notice?.hasPrefix(tr("续写在「", "Autocomplete wasn't used in")) == true,
            "none taken: it stops there and says so (\(controller.notice ?? "none"))")
        let menu = controller.menu()
        let stoppedMenu = menu?.items.first { $0.title.hasPrefix(tr("这个 App：", "This App: ")) }?.submenu?.items.map(\.title) ?? []
        check(
            !stoppedMenu.contains {
                $0.hasPrefix(tr("续写", "Autocomplete")) || $0.hasPrefix(tr("跟全局一样（在这里没用上", "Same as everywhere (stopped"))
            }
                && menu?.items.contains { $0.action == #selector(AllInOneIMEInputController.toggleAutocomplete(_:)) } == true,
            "the input menu has the switch, This App no autocomplete choice of its own (\(stoppedMenu))")
        let turnedOn = store.metrics.turnedOn
        settings.autocomplete = false
        controller.activateServer(harness)
        settings.autocomplete = true
        controller.activateServer(harness)
        check(
            !store.stopped(in: "com.allinoneime.selftest.harness") && store.metrics.turnedOn == turnedOn + 1,
            "turned on again by the search's Change: counted, and the app starts over")
        store.learn { $0.restart() }

        let caretBefore = client.caretRect
        let fieldBefore = (client.document, client.selection, client.insertionPoint, client.inserted)
        (client.document, client.selection, client.insertionPoint, client.knowsRanges) = ("", nil, nil, false)
        client.caretRect = .zero
        client.bundleIDOverride = "com.example.no-caret"
        controller.clientOverride = client
        controller.activateServer(client)
        client.inserted.removeAll()
        routed()
        type("Hello wor", controller, client)
        let line = pump(timeout: 3) { CandidatePanel.shared.view.model.rows.first?.label == "Tab" }
        check(
            line && CandidatePanel.shared.view.model.rows.first?.text == "ld, how are you?",
            "no caret rect: a line of the candidate panel (\(CandidatePanel.shared.view.model.rows.map(\.text)))")
        now += 0.5
        check(
            press(controller, client, "\t", code: VirtualKey.tab) && client.inserted.last == "ld, how are you?", "Tab puts it in there too")
        (client.caretRect, client.bundleIDOverride, controller.clientOverride, client.knowsRanges) = (caretBefore, nil, harness, true)
        (client.document, client.selection, client.insertionPoint, client.inserted) = fieldBefore
        controller.activateServer(harness)

        let window = harness.window.frame
        let narrow = NSRect(x: window.minX, y: window.minY, width: 160, height: window.height)
        controller.fieldFrame = { narrow }
        harness.bundleID = "com.allinoneime.selftest.narrow"
        controller.activateServer(harness)
        routed()
        harness.text = "Hello wo"
        harnessType("r", controller, harness)
        let narrowShown = ghost("ld, how are you?")
        check(
            narrowShown && GhostOverlay.shared.frame.maxX <= narrow.maxX + 0.5
                && GhostOverlay.shared.frame.minX > AllInOneIMEInputController.caretRect(harness)?.minX ?? .infinity,
            "a narrow field: cut at its edge (field to \(narrow.maxX), text \(narrowShown ? "\(GhostOverlay.shared.frame)" : "not shown"))")
        harnessKey(controller, harness, "\u{1B}", code: VirtualKey.escape)
        controller.fieldFrame = { nil }
        harness.bundleID = "com.allinoneime.selftest.harness"
        controller.activateServer(harness)

        let redaction = settings.redaction
        settings.redaction = RedactionSettings(enabled: true)
        let hiding = settings
        controller.services.converter = AutocompleteStubCloud.converter { hiding }
        controller.activateServer(harness)
        routed()
        let long = String(repeating: "We went over the plan again today. ", count: 50)
        harness.text = long + "Write to ann@example.com and let me kno"
        harnessType("w", controller, harness)
        check(ghost(" when you are free.", within: 5), "a suggestion with the hidden words on (\(GhostOverlay.shared.text ?? "none"))")
        let body = model.sent.last ?? ""
        let before =
            model.message(of: body).components(separatedBy: "<before>").dropFirst().first?
            .components(separatedBy: "</before>").first ?? ""
        print("  sent: …\(before.suffix(60)) (\(before.count) characters)")
        check(
            before.count == 1500 - "ann@example.com".count + "[EMAIL_1]".count && !body.contains("ann@example.com")
                && body.contains("[EMAIL_1]"),
            "what went there: the caret's line, its last 1,500 characters, the email hidden (\(before.count) characters)")
        harnessKey(controller, harness, "\u{1B}", code: VirtualKey.escape)
        settings.redaction = redaction

        let metrics = store.metrics
        check(
            metrics.shown >= 8 && metrics.accepted >= 3 && metrics.p90 != nil
                && menuItem(toggle)?.toolTip == metrics.summary(language: UIText.language),
            "counted on this Mac: \(metrics.summary(language: "en") ?? "nothing"); the menu's tooltip says so")
    }

    static func testAutocompleteSwitch(_ controller: AllInOneIMEInputController, _ toggle: Selector, _ menuItem: (Selector) -> NSMenuItem?)
    {
        let store = AutocompleteSwitch.store
        func line() -> NSMenuItem? {
            let items = controller.menu()?.items ?? []
            guard let index = items.firstIndex(where: { $0.action == toggle }), items.indices.contains(index + 1) else { return nil }
            return items[index + 1].tag == AllInOneIMEInputController.autocompleteDestinationTag ? items[index + 1] : nil
        }
        let (secrets, openSignIn, foundAnother) = (Platform.current.secrets, AutocompleteSwitch.openSignIn, AutocompleteSwitch.foundAnother)
        var signIns = 0
        Platform.current.secrets = .inMemory()
        AutocompleteSwitch.openSignIn = { signIns += 1 }
        AutocompleteSwitch.foundAnother = {}
        func account(_ change: () throws -> Void, signedIn: Bool) -> Bool {
            try? change()
            AutocompleteSwitch.cloudAccountChanged()
            return pump(timeout: 5) {
                let shown = AutocompleteSwitch.shown(LiveConfig.current)
                return shown.available && (shown.reason != .signIn) == signedIn
            }
        }
        defer {
            Platform.current.secrets = secrets
            (AutocompleteSwitch.openSignIn, AutocompleteSwitch.foundAnother) = (openSignIn, foundAnother)
            AutocompleteSwitch.cloudAccountChanged()
        }
        let (ai, cloud) = ((try? Config.load())?.ai, Provider.hosted.displayName)
        let title = tr("续写（Beta） · \(cloud)", "Autocomplete (Beta) · \(cloud)")
        check(
            account({ try APIKeys.remove(.hosted) }, signedIn: false) && ai != .provider(.hosted) && menuItem(toggle)?.title == title
                && menuItem(toggle)?.state == .off && line()?.title == AutocompleteSwitch.words.reason(.signIn),
            "signed out, another AI for the commands: 续写 is off, of AllInOneIME Cloud, and says it needs the sign-in (\(menuItem(toggle)?.title ?? "none"), \(line()?.title ?? "none"))"
        )
        controller.toggleAutocomplete(nil)
        check(
            signIns == 1 && (try? Config.load())?.autocomplete != true,
            "the switch asks for the sign-in and changes nothing yet (\(signIns))")
        check(
            account({ try APIKeys.save("test-session-not-a-real-one", for: .hosted) }, signedIn: true)
                && line()?.title == AutocompleteSwitch.words.destinationLines(LiveConfig.current).first
                && line()?.title.contains(cloud) == true
                && line()?.isEnabled == false, "signed in: under it, what each pause sends there (\(line()?.title ?? "none"))")
        let visible = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        controller.toggleAutocomplete(nil)
        let asked = NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) && !visible.contains(ObjectIdentifier($0)) }
        check(
            (try? Config.load())?.cloudAutocompleteAllowed == true && (try? Config.load())?.ai == ai && signIns == 1
                && NSApp.modalWindow == nil && asked.isEmpty && menuItem(toggle)?.state == .on,
            "one click: on, no question, the AI for the commands as it was (\(asked.map(\.title)))")
        controller.toggleAutocomplete(nil)
        check(
            (try? Config.load())?.autocomplete == false && store.metrics.turnedOn == 1 && store.metrics.turnedOffWithinADay == 1,
            "off again; counted as turned off within a day (\(store.metrics.turnedOn), \(store.metrics.turnedOffWithinADay))")
    }

    static func snapshotGhost(_ harness: HarnessTextClient, to url: URL) {
        let view = harness.textView
        let ghost = GhostOverlay.shared.ghost
        let frame = GhostOverlay.shared.frame
        let light = NSAppearance(named: .aqua) ?? NSAppearance.currentDrawing()
        let (before, ghostBefore) = (harness.window.appearance, ghost.appearance)
        (harness.window.appearance, ghost.appearance) = (light, light)
        defer { (harness.window.appearance, ghost.appearance) = (before, ghostBefore) }
        view.needsDisplay = true
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let inWindow = harness.window.convertPoint(fromScreen: NSPoint(x: frame.minX, y: frame.minY))
        let top = view.convert(inWindow, from: nil)
        let composed = NSImage(size: view.bounds.size, flipped: false) { rect in
            rep.draw(in: rect)
            light.performAsCurrentDrawingAppearance {
                NSGraphicsContext.saveGraphicsState()
                let transform = NSAffineTransform()
                transform.translateX(by: top.x, yBy: rect.height - top.y)
                transform.concat()
                ghost.draw(NSRect(origin: .zero, size: frame.size))
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        guard let tiff = composed.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return }
        try? png.write(to: url)
    }
}
