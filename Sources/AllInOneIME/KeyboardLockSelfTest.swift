import AllInOneIMECore
import AppKit

extension SelfTest {
    static func testOneAtCommands(_ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        testOneAtList(controller, client)
        testKeyboardLockCommand(controller, client)
    }

    static func testKeyboardLockCommand(_ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        let t = controller.composer.commandTrigger
        section("Lock Keyboard after \(t) (nothing is locked)", needs: .composing)
        let field = FakeTextClient(), before = KeyboardLockScreen.lockFromCommand
        var locks = 0
        KeyboardLockScreen.lockFromCommand = { locks += 1 }
        controller.activateServer(field)
        defer {
            KeyboardLockScreen.lockFromCommand = before
            controller.commitComposition(field)
            controller.composer.setInputMode(settings.defaultInput)
            controller.activateServer(client)
        }
        func ask(_ typed: String, in language: Language, returns: Int = 1) -> Bool {
            controller.commitComposition(field)
            (field.document, field.marked, field.inserted, locks) = ("", "", [], 0)
            controller.composer.setInputMode(language)
            magicKey(controller, field)
            type(typed, controller, field)
            let named = controller.composer.oneAtRows.first == .command(.lockKeyboard)
            for _ in 1..<returns {
                _ = enter(controller, field)
                let lockedEarly = pump(timeout: 0.3) { locks > 0 }
                guard !lockedEarly, controller.composer.oneAt?.text == typed else { return false }
            }
            _ = enter(controller, field)
            return named && pump(timeout: 2) { locks == 1 } && field.inserted.joined().isEmpty && controller.preedit.isEmpty
        }
        check(ask("lock keyboard", in: .english), "\(t)lock keyboard ⏎ locks, nothing goes in (\(locks), \(field.inserted))")
        check(ask("lock", in: .chinese), "\(t)lock ⏎ locks while typing Chinese (\(locks), \(field.inserted))")
        check(ask("suojianpan ", in: .chinese), "\(t)suojianpan Space ⏎ locks (\(locks), \(controller.composer.oneAt?.text ?? "-"))")
        check(ask("cajianpan ", in: .chinese), "\(t)cajianpan Space ⏎ locks (\(locks), \(controller.composer.oneAt?.text ?? "-"))")
        check(ask("lock keyboard", in: .chinese, returns: 2), "\(t)lock keyboard ⏎ ⏎ locks while typing Chinese (\(locks), \(controller.composer.oneAt?.text ?? "-"))")
        _ = (ask("suojianpan", in: .chinese), pump(timeout: 0.3) { false })
        check(locks == 0 && controller.composer.oneAt?.text == "suojianpan",
              "\(t)suojianpan ⏎ puts the letters in and doesn't lock (\(locks), \(controller.composer.oneAt?.text ?? "-"))")
    }
}
