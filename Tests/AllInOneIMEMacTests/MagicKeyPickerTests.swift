import AllInOneIMECore
import Testing

@testable import AllInOneIMEMac

/// Settings → Common's magic key card, closed or open (`MagicKeyPicker`): closed it shows the key in use alone; the big
/// key (or Change) opens the row of keys, the Mac keyboard's number row; Esc or the big key again closes it with nothing
/// changed; a key chosen in the row turns into the magic key, then the row closes and its symbol is the one to save.
struct MagicKeyPickerTests {
    /// The row is the number row, left to right, each key printed as on a U.S. Mac keyboard (owner, 2026-12-01).
    @Test func theRowIsTheNumberRowLeftToRight() {
        #expect(MagicKeyPicker.row.map(\.symbol) == ["~", "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "_", "+"])
        #expect(MagicKeyPicker.row.map(\.base) == ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="])
    }

    /// Every symbol the magic key is picked from has its key, in the row's order; ( ) and _ are there but can't be chosen.
    @Test func theKeysThatCanBeChosenAreTheMagicKeysSymbols() {
        let symbols = MagicKeyPicker.row.map(\.symbol)
        #expect(symbols.filter(MagicKeyPicker.canChoose) == Config.commandTriggers)
        #expect(symbols.filter { !MagicKeyPicker.canChoose($0) } == ["(", ")", "_"])
        for symbol in ["(", ")", "_"] {
            var picker = MagicKeyPicker(isOpen: true)
            let started = picker.choose(symbol)
            #expect(!started, "\(symbol) was chosen")
            #expect(picker.choosing == nil && picker.isOpen)
        }
    }

    /// ! $ ^ are new; | is no longer offered, but a config file that has it keeps it.
    @Test func theNewSymbolsAreOfferedAndTheBarIsKept() {
        for symbol in ["!", "$", "^"] { #expect(MagicKeyPicker.canChoose(symbol), "\(symbol)") }
        #expect(!MagicKeyPicker.canChoose("|"))
        #expect(!MagicKeyPicker.row.contains { $0.symbol == "|" })
        #expect(Config.validCommandTrigger("|"))
        var config = Config.default
        config.commandTrigger = "|"
        #expect(config.commandTrigger == "|")
    }

    /// The thirteen keys fit the width they're given (the card's, measured as it is laid out): never wider than it, as
    /// large as it lets them be, up to 40 pt, from the narrowest width that has room for them at 24 pt, their smallest.
    /// How wide the card is in a window of a given width is the window's layout, which this doesn't reach.
    @Test func theRowFitsTheCard() {
        let narrowest = MagicKeyPicker.width(keySize: 24)
        for width in stride(from: narrowest, through: 1200, by: 0.5) {
            let size = MagicKeyPicker.keySize(forWidth: width)
            #expect(MagicKeyPicker.width(keySize: size) <= width, "\(width): keys of \(size)")
            #expect(size == 40 || MagicKeyPicker.width(keySize: size + 0.5) > width, "\(width): keys of \(size) could be larger")
        }
        #expect(MagicKeyPicker.keySize(forWidth: narrowest - 0.5) == 24)
        #expect(MagicKeyPicker.keySize(forWidth: 2000) == 40)
    }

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
