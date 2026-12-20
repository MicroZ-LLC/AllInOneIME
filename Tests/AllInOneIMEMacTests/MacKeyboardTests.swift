import Testing
@testable import AllInOneIMECore

struct MacKeyboardTests {
    @Test func anISOKeyboardsTwoKeysAreSwapped() {
        #expect(MacKeyboard.usage(0x0A, iso: true) == 0x35)
        #expect(MacKeyboard.usage(0x32, iso: true) == 0x64)
        #expect(MacKeyboard.keyCode(usage: 0x35, iso: true) == 0x0A)
        #expect(MacKeyboard.keyCode(usage: 0x64, iso: true) == 0x32)
        #expect(MacKeyboard.usage(0x0A, iso: false) == 0x64 && MacKeyboard.usage(0x32, iso: false) == 0x35)
        for entry in MacKeyCodes.entries where entry.usage != 0 {
            #expect(MacKeyboard.usage(entry.code, iso: false) == entry.usage)
            #expect(MacKeyboard.keyCode(usage: entry.usage, iso: false) == entry.code)
            if entry.code != 0x0A, entry.code != 0x32 { #expect(MacKeyboard.usage(entry.code, iso: true) == entry.usage) }
            #expect(MacKeyboard.keyCode(usage: MacKeyboard.usage(entry.code, iso: true), iso: true) == entry.code)
        }
        #expect(MacKeyboard.keyCode(usage: 0x46, iso: true) == nil)
    }

    @Test func theSwappedKeysTypeAsBefore() {
        for code: UInt16 in [0x0A, 0x32] {
            #expect(MacKeyCodes.key(code) == .character)
            #expect(PackData.hangul.jamo(keyCode: code, shift: false) == nil && PackData.hangul.jamo(keyCode: code, shift: true) == nil)
            for iso in [false, true] {
                let event = KeyEvent(keyCode: code, usage: MacKeyboard.usage(code, iso: iso), characters: "§")
                #expect(event.key == .character && event.keyCode == code)
                #expect(PackData.hangul.jamo(usage: event.usage, shift: false) == nil)
            }
        }
    }
}
