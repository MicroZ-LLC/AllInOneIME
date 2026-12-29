import AppKit
import Testing
@testable import AllInOneIMEMac

struct FirstKeyAfterRestartTests {
    final class AppInFront {
        private var connected = false
        private(set) var textTypedPlain: [CGKeyCode] = []
        private(set) var keysToInputMethod: [CGKeyCode] = []

        func receive(_ event: CGEvent) {
            let wasConnected = connected
            connected = true
            guard event.type == .keyDown else { return }
            let key = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            if wasConnected { keysToInputMethod.append(key) } else { textTypedPlain.append(key) }
        }
    }

    static let letterN: CGKeyCode = 0x2D

    static func press(_ key: CGKeyCode) throws -> CGEvent {
        try #require(CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: key, keyDown: true))
    }

    static func posted(selected: Bool = true, allowed: Bool = true, flags: CGEventFlags = []) -> [CGEvent] {
        var events: [CGEvent] = []
        PostedKeys.reconnectApps(isSelected: { selected }, mayPost: { allowed }, flags: flags, post: { events.append($0) })
        return events
    }

    @Test func theFirstKeyAfterARestartReachesTheInputMethod() throws {
        let app = AppInFront()
        PostedKeys.reconnectApps(isSelected: { true }, mayPost: { true }, flags: [], post: app.receive)
        app.receive(try Self.press(Self.letterN))
        #expect(app.keysToInputMethod == [Self.letterN], "the first key was lost to the input method")
        #expect(app.textTypedPlain.isEmpty, "the first key went into the field as plain text")
    }

    @Test func whatIsPostedPressesNoKeyAndKeepsCapsLock() throws {
        let plain = Self.posted(), locked = Self.posted(flags: .maskAlphaShift)
        #expect(plain.map(\.type) == [.flagsChanged] && locked.map(\.type) == [.flagsChanged])
        #expect(try #require(plain.first).flags.rawValue & PostedKeys.Key.held == 0)
        #expect(try #require(locked.first).flags.contains(.maskAlphaShift))
        #expect(PostedKeys.isMarked(try #require(plain.first)))
    }

    @Test func nothingIsPostedWithAnotherInputSourceOrWithoutPermission() {
        #expect(Self.posted(selected: false).isEmpty)
        #expect(Self.posted(allowed: false).isEmpty)
    }

    @Test(arguments: [CGEventFlags.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn])
    func aHeldModifierIsLeftToItsOwnRelease(_ held: CGEventFlags) {
        #expect(Self.posted(flags: held).isEmpty)
    }

    @Test func theInputMethodAsksAppsToReconnectWhenItStarts() throws {
        let main = try HangSuspectsWiringTests().code("Sources/AllInOneIME/main.swift")
        let server = try #require(main.range(of: "let server = IMKServer(")), run = try #require(main.range(of: "{ app.run() }"))
        #expect(main[server.upperBound..<run.lowerBound].contains("LaunchReconnect.schedule()"))
    }
}
