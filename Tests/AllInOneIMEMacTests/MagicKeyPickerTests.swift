import AllInOneIMECore
import Testing

@testable import AllInOneIMEMac

struct MagicKeyPickerTests {
    @Test func theRowIsTheNumberRowLeftToRight() {
        #expect(MagicKeyPicker.row.map(\.symbol) == ["~", "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "_", "+"])
        #expect(MagicKeyPicker.row.map(\.base) == ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="])
    }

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

    @Test func theNewSymbolsAreOfferedAndTheBarIsKept() {
        for symbol in ["!", "$", "^"] { #expect(MagicKeyPicker.canChoose(symbol), "\(symbol)") }
        #expect(!MagicKeyPicker.canChoose("|"))
        #expect(!MagicKeyPicker.row.contains { $0.symbol == "|" })
        #expect(Config.validCommandTrigger("|"))
        var config = Config.default
        config.commandTrigger = "|"
        #expect(config.commandTrigger == "|")
    }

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
