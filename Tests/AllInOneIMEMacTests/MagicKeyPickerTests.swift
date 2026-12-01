import AllInOneIMECore
import Testing

@testable import AllInOneIMEMac

/// Settings → Common's magic key card, closed or open (`MagicKeyPicker`): closed it shows the key in use alone; the big
/// key (or Change) opens the row of keys; Esc or the big key again closes it with nothing changed; a key chosen in the
/// row turns into the magic key, then the row closes and its symbol is the one to save.
struct MagicKeyPickerTests {
    @Test func startsClosed() {
        let picker = MagicKeyPicker()
        #expect(!picker.isOpen)
        #expect(picker.choosing == nil)
    }

    @Test func theBigKeyOpensAndClosesTheRow() {
        var picker = MagicKeyPicker()
        picker.toggle()
        #expect(picker.isOpen)
        picker.toggle()
        #expect(!picker.isOpen)
        #expect(picker.choosing == nil)
    }

    @Test func escClosesAnOpenRowOnly() {
        var picker = MagicKeyPicker()
        let whileClosed = picker.close()
        #expect(!whileClosed, "Esc with the row closed is the window's, not the card's")
        picker.toggle()
        let whileOpen = picker.close()
        #expect(whileOpen)
        #expect(!picker.isOpen)
    }

    @Test func chooseTurnsTheKeyThenCloses() {
        var picker = MagicKeyPicker()
        picker.toggle()
        let started = picker.choose("#")
        #expect(started)
        // The key turns into the magic key in the open row first.
        #expect(picker.isOpen)
        #expect(picker.choosing == "#")
        let chosen = picker.finish()
        #expect(chosen == "#")
        #expect(!picker.isOpen)
        #expect(picker.choosing == nil)
    }

    @Test func everySymbolCanBeChosen() {
        for symbol in Config.commandTriggers {
            var picker = MagicKeyPicker(isOpen: true)
            let started = picker.choose(symbol)
            #expect(started, "\(symbol)")
            let chosen = picker.finish()
            #expect(chosen == symbol)
            #expect(!picker.isOpen)
        }
    }

    @Test func nothingIsChosenWithTheRowClosed() {
        var picker = MagicKeyPicker()
        let started = picker.choose("#")
        #expect(!started)
        #expect(picker.choosing == nil)
        let chosen = picker.finish()
        #expect(chosen == nil)
        #expect(!picker.isOpen)
    }

    @Test func onlyTheMagicKeysSymbolsCanBeChosen() {
        var picker = MagicKeyPicker(isOpen: true)
        let letter = picker.choose("a")
        let empty = picker.choose("")
        #expect(!letter && !empty)
        #expect(picker.choosing == nil)
        #expect(picker.isOpen)
    }

    @Test func aSecondKeyWaitsForTheFirst() {
        var picker = MagicKeyPicker(isOpen: true)
        let first = picker.choose("#")
        let second = picker.choose("%")
        #expect(first && !second)
        let chosen = picker.finish()
        #expect(chosen == "#")
    }

    @Test func theRowClosesWithTheChosenKeyNotBeforeIt() {
        var picker = MagicKeyPicker(isOpen: true)
        _ = picker.choose("~")
        picker.toggle()
        let esc = picker.close()
        #expect(esc, "Esc while a key is being chosen is still the card's")
        #expect(picker.isOpen && picker.choosing == "~", "the big key or Esc doesn't undo a key already chosen")
        let chosen = picker.finish()
        #expect(chosen == "~")
        #expect(!picker.isOpen)
    }

    @Test func finishWithNothingChosenLeavesTheRowAsItWas() {
        var picker = MagicKeyPicker(isOpen: true)
        let chosen = picker.finish()
        #expect(chosen == nil)
        #expect(picker.isOpen)
    }
}
