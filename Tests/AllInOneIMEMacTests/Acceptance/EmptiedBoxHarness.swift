enum EmptiedBoxHarness {
    static let swift = #"""

    enum FakeBox {
        struct Shown: Sendable {
            var text = ""
            var caret = 0
            var selected = 0
            var classes: [String] = []
            var size = CGSize(width: 300, height: 40)
            var password = false
            var focused = true
            var failing: Set<String> = []
        }
        struct Read: Sendable {
            var name: String
            var at: TimeInterval
            var onMain: Bool
        }
        struct State: Sendable {
            var shown: Shown?
            var afterTheCaret: Shown?
            var reads: [Read] = []
        }
        static let role = "AXTextArea"
        static let state = OSAllocatedUnfairLock(initialState: State())

        static func show(_ shown: Shown) {
            state.withLock { $0.shown = shown }
            let box = FakeNode(role: role, subrole: shown.password ? "AXSecureTextField" : nil, selection: true,
                               failing: shown.failing, focused: shown.focused)
            FakeAX.set(FakeNode(role: "AXWindow", subrole: "AXStandardWindow", children: [box]), focusError: .cannotComplete)
        }

        static func clearReads() { state.withLock { $0.reads = [] } }
        static func reads(_ names: Set<String> = ["AXNumberOfCharacters"]) -> [Read] {
            state.withLock { $0.reads.filter { names.contains($0.name) } }
        }

        private static func note(_ name: String) {
            let read = Read(name: name, at: ProcessInfo.processInfo.systemUptime, onMain: Thread.isMainThread)
            state.withLock { $0.reads.append(read) }
        }

        static var caret: Int {
            note("AXSelectedTextRange")
            let (shown, next) = state.withLock { state -> (Shown?, Shown?) in
                defer { state.afterTheCaret = nil }
                return (state.shown, state.afterTheCaret)
            }
            if let next { show(next) }
            return shown?.caret ?? 0
        }

        static var selected: Int { state.withLock { $0.shown?.selected ?? 0 } }

        static func copy(_ node: FakeNode, _ name: String) -> (AXError, CFTypeRef?)? {
            guard node.role == role, let shown = state.withLock({ $0.shown }) else { return nil }
            switch name {
            case "AXPosition":
                var corner = CGPoint(x: 100, y: 100)
                return (.success, AXValueCreate(.cgPoint, &corner))
            case "AXSize":
                var size = shown.size
                return (.success, AXValueCreate(.cgSize, &size))
            case "AXNumberOfCharacters":
                note(name)
                return (.success, shown.text.utf16.count as CFNumber)
            case "AXValue":
                note(name)
                return (.success, shown.text as CFString)
            case "AXDOMClassList": return (.success, shown.classes as CFArray)
            default: return nil
            }
        }
    }

    @MainActor
    enum EmptiedBox {
        static let sent = "hi there"
        static let codes: [Character: UInt16] = ["h": 4, "i": 34, " ": 49, "t": 17, "e": 14, "r": 15]
        static var field: OffMainField { TakeoverTap.field }
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
        static var asked: TimeInterval = 0

        static func run(_ way: String) {
            TakeoverTap.standInClient()
            field.app = "com.apple.finder"
            controller.passwordField = { false }
            controller.services.emptiedUnseen = { _ in true }
            controller.services.pointerUsedWithin = { _ in false }
            controller.services.buttonUsedWithin = { _ in false }
            controller.services.keyPressedWithin = { _ in false }
            controller.services.pointerMovedWithin = { _ in false }
            switch way {
            case "tap-box-apps": apps()
            case "tap-box-ways": ways()
            case "tap-box-empty": empty()
            case "tap-box-more-unseen": moreUnseen()
            case "tap-box-times": times()
            case "tap-box-newer": newer()
            case "tap-box-secure": secure()
            case "tap-box-password": password()
            case "tap-box-password-later": passwordLater()
            case "tap-box-unread": unread()
            case "tap-box-after-return": afterReturn()
            case "tap-box-guarded-return": guardedReturn()
            default: exit(3)
            }
        }

        static func apps() {
            let services = SessionServices.mac
            for app in ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "com.tencent.xinWeChat",
                        "com.apple.Safari", "com.apple.Terminal", "com.apple.TextEdit", "com.apple.finder"] {
                OffMain.say(app, services.emptiedUnseen(app))
            }
            OffMain.say("none", services.emptiedUnseen(nil))
            OffMain.say("unnamed", services.emptiedUnseen(""))
        }

        static func key(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], plain: String? = nil) -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: plain ?? characters,
                                               isARepeat: false, keyCode: code) else { exit(3) }
            return controller.handle(event, client: field)
        }

        static func typeText() {
            controller.deactivateServer(field)
            field.insertText("", replacementRange: NSRange(location: 0, length: field.length()))
            FakeBox.show(box(sent, caret: sent.count))
            controller.services.emptiedUnseen = { _ in false }
            controller.activateServer(field)
            controller.services.emptiedUnseen = { _ in true }
            AllInOneIMEInputController.pointerOwner = nil
            OffMain.pump(0.05)
            for letter in sent {
                let text = String(letter)
                if !key(text, codes[letter] ?? 0) { field.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
                OffMain.pump(0.005)
            }
            guard field.document == sent else {
                print("FAIL the field holds \(field.document)")
                exit(3)
            }
        }

        static func passedOn(_ characters: String = "\r", _ code: UInt16 = 36, _ flags: NSEvent.ModifierFlags = []) {
            FakeBox.clearReads()
            asked = now
            guard !key(characters, code, flags) else {
                print("FAIL key \(code) wasn't passed on to the app")
                exit(3)
            }
        }

        static func wait(_ seconds: TimeInterval) { OffMain.pump(max(0, asked + seconds - now)) }

        static func answered(reads: Int = 1, _ name: String = "AXSelectedTextRange", within seconds: TimeInterval = 3) {
            wait(0.15)
            OffMain.pump(seconds) { FakeBox.reads([name]).filter { !$0.onMain }.count >= reads }
            OffMain.pump(0.08)
        }

        static func send(_ shown: FakeBox.Shown = .init()) {
            typeText()
            FakeBox.show(shown)
            passedOn()
        }

        static func click(_ shown: FakeBox.Shown = .init()) {
            typeText()
            FakeBox.show(shown)
            FakeBox.clearReads()
            asked = now
            controller.pointerDown()
        }

        static func magicKey() -> String {
            let taken = key("@", 19, .shift, plain: "2"), open = controller.composer.isComposing
            controller.deactivateServer(field)
            guard taken == open else { return "taken \(taken), open \(open)" }
            return open ? "list" : "character"
        }

        static func ways() {
            let keys: [(String, String, UInt16, NSEvent.ModifierFlags)] = [
                ("return", "\r", 36, []), ("keypadEnter", "\u{3}", 76, []), ("commandReturn", "\r", 36, .command),
                ("controlReturn", "\r", 36, .control)]
            for (name, characters, code, flags) in keys {
                typeText()
                FakeBox.show(.init())
                passedOn(characters, code, flags)
                answered()
                OffMain.say(name, magicKey())
            }
            click()
            answered()
            OffMain.say("click", magicKey())

            click()
            OffMain.say("clickAtOnce", magicKey())

            typeText()
            controller.deactivateServer(field)
            FakeBox.show(.init())
            FakeBox.clearReads()
            asked = now
            controller.activateServer(field)
            AllInOneIMEInputController.pointerOwner = nil
            answered()
            OffMain.say("focus", magicKey())

            send(box(sent, caret: sent.count))
            answered()
            OffMain.say("notEmptied", magicKey())
        }

        static func box(_ text: String = "", caret: Int = 0, width: CGFloat = 300, height: CGFloat = 40) -> FakeBox.Shown {
            FakeBox.Shown(text: text, caret: caret, size: CGSize(width: width, height: height))
        }

        static func empty() {
            let empty: [(String, FakeBox.Shown)] = [
                ("nothing", box()), ("lineBreak", box("\n")), ("space", box(" ")), ("noBreakSpace", box("\u{A0}")),
                ("zeroWidthSpace", box("\u{200B}")), ("byteOrderMarkAndLineBreak", box("\u{FEFF}\n")),
                ("smallestBox", box(width: 40, height: 12))]
            let not: [(String, FakeBox.Shown)] = [
                ("letter", box("x")), ("letterAndLineBreak", box("x\n")), ("textStillThere", box(sent, caret: sent.count)),
                ("caretBeforeText", box(sent)), ("caretAfterAnUnseenCharacter", box("\u{200B}", caret: 1)),
                ("caretInTheSecondLine", box("\n", caret: 1)), ("hiddenField", box(width: 1, height: 18)),
                ("narrow", box(width: 39)), ("low", box(height: 11))]
            for (kind, boxes) in [("empty", empty), ("not", not)] {
                for (name, shown) in boxes {
                    click(shown)
                    answered()
                    OffMain.say("\(kind).\(name)", magicKey())
                }
            }
            for (name, shown) in not {
                send(shown)
                answered()
                OffMain.say("notAfterReturn.\(name)", magicKey())
            }
        }

        static func moreUnseen() {
            let boxes = [("zeroWidthSpaces", "\u{200B}\u{200B}\u{200B}"), ("lineBreaks", "\n\n\n"), ("mixed", "\u{FEFF}\u{200B}\n"),
                         ("64", String(repeating: "\u{200B}", count: 64)), ("65", String(repeating: "\u{200B}", count: 65))]
            for (name, text) in boxes {
                click(box(text))
                answered()
                OffMain.say(name, magicKey())
            }
        }

        static func say(_ reads: [FakeBox.Read], since start: TimeInterval) {
            OffMain.say("times", reads.map { "\($0.at - start)" }.joined(separator: ","))
            OffMain.say("onMain", FakeBox.reads(["AXNumberOfCharacters", "AXValue", "AXSelectedTextRange"]).filter(\.onMain).count)
        }

        static func times() {
            send()
            wait(1.8)
            say(FakeBox.reads(), since: asked)
        }

        static func newer() {
            send()
            wait(0.2)
            let before = FakeBox.reads().count, clicked = now
            controller.pointerDown()
            OffMain.pump(1.8)
            OffMain.say("before", before)
            say(Array(FakeBox.reads().dropFirst(before)), since: clicked)
        }

        static func secureInputOnForTheReads(_ times: Int = .max) {
            let asks = OSAllocatedUnfairLock(initialState: 0)
            SecureInput.probe = {
                guard !Thread.isMainThread else { return nil }
                let ask = asks.withLock { asks -> Int in
                    asks += 1
                    return asks
                }
                return ask <= times ? { -1 } : nil
            }
        }

        static var allReads: Int { FakeBox.reads(["AXNumberOfCharacters", "AXValue", "AXSelectedTextRange"]).count }

        static func secure() {
            secureInputOnForTheReads()
            send()
            wait(1.3)
            OffMain.say("readsAfterReturn", allReads)

            secureInputOnForTheReads()
            click()
            wait(1.3)
            OffMain.say("readsWhileOn", allReads)
            OffMain.say("answerWhileOn", magicKey())

            secureInputOnForTheReads(2)
            click()
            answered()
            wait(1.5)
            say(FakeBox.reads(), since: asked)
            OffMain.say("answerOnceOff", magicKey())
        }

        static func password() {
            for (name, text) in [("empty", ""), ("dots", "\u{2022}\u{2022}"), ("space", " ")] {
                click(.init(text: text, password: true))
                wait(1.3)
                OffMain.say("\(name).counted", allReads)
                OffMain.say("\(name).answer", magicKey())

                send(.init(text: text, password: true))
                wait(1.3)
                OffMain.say("\(name).countedAfterReturn", allReads)
            }
        }

        static func passwordLater() {
            typeText()
            FakeBox.show(.init())
            FakeBox.state.withLock { $0.afterTheCaret = .init(text: "\u{2022}", password: true) }
            passedOn()
            answered()
            OffMain.say("caretRead", FakeBox.reads(["AXSelectedTextRange"]).count)
            OffMain.say("counted", FakeBox.reads(["AXNumberOfCharacters", "AXValue"]).count)
        }

        static var unreadable: [(String, FakeBox.Shown)] {
            let failing = ["AXSubrole", "AXSelectedTextRange", "AXPosition", "AXSize", "AXNumberOfCharacters", "AXDOMClassList"]
            return failing.map { ($0, .init(failing: [$0])) } + [
                ("noFocus", .init(focused: false)), ("AXValue", .init(text: "\n", failing: ["AXValue"])),
                ("selectedSpace", .init(text: " ", selected: 1)), ("codeEditor", .init(classes: ["native-edit-context", "monaco-editor"])),
            ]
        }

        static func unread() {
            for (name, shown) in unreadable {
                click(shown)
                wait(0.6)
                OffMain.say("never.\(name)", magicKey())

                click(box(shown.text))
                answered(reads: 1, name == "AXValue" ? "AXValue" : "AXNumberOfCharacters", within: 0.15)
                FakeBox.show(shown)
                wait(0.6)
                OffMain.say("later.\(name)", magicKey())
            }
            click(.init(failing: ["AXSelectedTextRange"]))
            wait(0.25)
            FakeBox.show(.init())
            answered()
            OffMain.say("readTheSecondTime", magicKey())

            click()
            filled("filledTheSecondTime")
        }

        static func filled(_ name: String) {
            answered(within: 0.15)
            let reads = FakeBox.reads(["AXSelectedTextRange"]).count
            FakeBox.show(box("x", caret: 1))
            answered(reads: reads + 1)
            OffMain.say(name, magicKey())
        }

        static func afterReturn() {
            for (name, shown) in unreadable {
                send(shown)
                wait(0.6)
                OffMain.say("failing.\(name)", magicKey())
            }
            send()
            OffMain.say("atOnce", magicKey())
            send()
            filled("filledTheSecondTime")
            send(.init(failing: ["AXSelectedTextRange"]))
            wait(0.25)
            FakeBox.show(box(sent, caret: sent.count))
            answered()
            OffMain.say("foundTheSecondTime", magicKey())
        }

        static func returned(_ name: String, before prepare: () -> Void = {}, after: () -> Void = {}) {
            typeText()
            FakeBox.show(.init())
            prepare()
            let before = field.asked
            passedOn()
            OffMain.say("\(name).fieldAsked", field.asked - before)
            after()
            wait(1.3)
            OffMain.say("\(name).boxRead", allReads)
            OffMain.say("\(name).answer", magicKey())
        }

        static func guardedReturn() {
            returned("plain")
            returned("secureInput", before: {
                SecureInput.probe = { { -1 } }
                guard !key("x", 7) else { exit(3) }
            }, after: { SecureInput.probe = { nil } })
            controller.passwordField = { true }
            returned("passwordField")
        }
    }
    """#
}
