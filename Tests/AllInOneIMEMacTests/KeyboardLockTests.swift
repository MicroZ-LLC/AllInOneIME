import AppKit
import Combine
import Foundation
import Testing
@testable import AllInOneIMEMac

@MainActor
struct KeyboardLockTests {
    @MainActor
    final class FakeMac {
        final class Hold: KeyHold {
            var goneOn = 0, letGone = 0, works = true, asked = {}, letsGo = {}
            func goOn() -> Bool {
                asked()
                goneOn += 1
                return works
            }
            func letGo() {
                letGone += 1
                letsGo()
            }
        }

        final class Watch: HangWatching {
            var alive = 0, ended = 0
            func mainThreadIsAlive() { alive += 1 }
            func end() { ended += 1 }
        }

        var allowed = true, password = false, opens = true, capsLock = false, now: TimeInterval = 1000
        var holds: [Hold] = []
        var watches: [Watch] = []

        var mac: KeyboardLock.Mac {
            KeyboardLock.Mac(allowsAccessibility: { self.allowed }, guardsPassword: { self.password }, holdKeys: {
                guard self.opens else { return nil }
                self.holds.append(Hold())
                return self.holds.last
            }, watchForHangs: {
                let watch = Watch()
                self.watches.append(watch)
                return watch
            }, capsLockIsOn: { self.capsLock }, setCapsLock: { self.capsLock = $0 }, uptime: { self.now })
        }
    }

    @Test func lockingHoldsTheKeysUntilUnlocked() throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        #expect(lock.stage == .locked(secondsLeft: 300))
        let hold = try #require(fake.holds.first)
        lock.lock()
        #expect(fake.holds.count == 1)
        #expect(hold.letGone == 0)
        lock.unlock()
        #expect(lock.stage == .off)
        #expect(hold.letGone == 1)
    }

    @Test func theKeysComeBackAfterFiveMinutes() throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        let hold = try #require(fake.holds.first), before = hold.goneOn
        fake.now += 299.5
        lock.check()
        #expect(lock.stage == .locked(secondsLeft: 1))
        #expect(hold.goneOn == before + 1)
        fake.now += 1
        lock.check()
        #expect(lock.stage == .off)
        #expect(hold.letGone == 1)
    }

    @Test func itSaysSoWhenTheKeysCannotBeHeld() {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.allowed = false
        lock.lock()
        #expect(lock.stage == .refused(.accessibility))
        (fake.allowed, fake.password) = (true, true)
        lock.lock()
        #expect(lock.stage == .refused(.passwordField))
        (fake.password, fake.opens) = (false, false)
        lock.lock()
        #expect(lock.stage == .refused(.system))
        #expect(fake.holds.isEmpty)
        lock.unlock()
        #expect(lock.stage == .off)
    }

    @Test(arguments: [true, false])
    func losingTheKeysMidwayLetsGoAndSaysSo(password: Bool) throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        if password { fake.password = true } else { fake.allowed = false }
        lock.check()
        #expect(lock.stage == .refused(password ? .passwordField : .accessibility))
        #expect(try #require(fake.holds.first).letGone == 1)
    }

    @Test func aTapThatMacOSNoLongerServesIsNotShownAsALock() throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        let hold = try #require(fake.holds.first)
        hold.works = false
        lock.check()
        #expect(lock.stage == .refused(.system))
        #expect(hold.letGone == 1)
    }

    @Test func theNoteThatTheKeyboardIsNotLockedGoesAwayByItself() {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.password = true
        lock.lock()
        fake.now += KeyboardLock.refusalShows - 1
        lock.check()
        #expect(lock.stage == .refused(.passwordField))
        fake.now += 1
        lock.check()
        #expect(lock.stage == .off)
    }

    @Test(arguments: [true, false])
    func aHangIsWatchedForAsLongAsTheScreensAreCovered(refused: Bool) throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.password = refused
        lock.lock()
        let watch = try #require(fake.watches.first), before = watch.alive
        lock.check()
        #expect(watch.alive == before + 1)
        #expect(watch.ended == 0)
        lock.unlock()
        #expect(lock.stage == .off)
        #expect(watch.ended == 0)
        let whileOpening = watch.alive
        lock.check()
        #expect(watch.alive == whileOpening + 1)
        #expect(lock.stage == .off)
        lock.coverIsGone()
        #expect(watch.ended == 1)
        #expect(fake.watches.count == 1)
    }

    @Test func lockingAgainWhileTheCoverFadesKeepsTheHangWatch() throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        lock.unlock()
        lock.lock()
        #expect(fake.watches.count == 1)
        #expect(try #require(fake.watches.first).ended == 0)
        lock.unlock()
        lock.coverIsGone()
        lock.lock()
        #expect(fake.watches.count == 2)
        lock.unlock()
        lock.coverIsGone()
    }

    @Test(arguments: [true, false])
    func theCoverNoLongerSaysLockedWhenTheKeysComeBack(refused: Bool) throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        let hold = try #require(fake.holds.first)
        let watch = try #require(fake.watches.first), before = (goneOn: hold.goneOn, alive: watch.alive)
        var letGoneWhenTold: Int?
        let cover = lock.$stage.dropFirst().sink { _ in
            letGoneWhenTold = hold.letGone
            #expect(hold.goneOn == before.goneOn + 1)
            #expect(watch.alive == before.alive + 1)
        }
        fake.password = refused
        if refused { lock.check() } else { lock.unlock() }
        #expect(letGoneWhenTold == 0)
        #expect(hold.letGone == 1)
        cover.cancel()
        lock.unlock()
        lock.coverIsGone()
    }

    @Test func theHangWatchStartsAnewOnlyOnceTheKeysAreHeldForLonger() throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        let hold = try #require(fake.holds.first), watch = try #require(fake.watches.first), before = watch.alive
        var aliveWhenAsked: Int?
        hold.asked = { aliveWhenAsked = watch.alive }
        lock.check()
        #expect(aliveWhenAsked == before)
        #expect(watch.alive == before + 1)
        lock.unlock()
    }

    @Test func lockingAgainAfterARefusalLocks() {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.password = true
        lock.lock()
        fake.password = false
        lock.lock()
        #expect(lock.stage == .locked(secondsLeft: 300))
        lock.unlock()
        #expect(lock.stage == .off)
    }

    @Test(arguments: [true, false])
    func capsLockIsAsItWasBeforeTheWipe(on: Bool) {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.capsLock = on
        lock.lock()
        fake.capsLock = !on
        lock.unlock()
        #expect(fake.capsLock == on)
    }

    @Test(arguments: [true, false])
    func aCapsLockPressedInAPasswordFieldStays(on: Bool) {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.capsLock = on
        lock.lock()
        (fake.password, fake.capsLock) = (true, !on)
        lock.check()
        #expect(lock.stage == .refused(.passwordField))
        #expect(fake.capsLock == !on)
    }

    @Test(arguments: [true, false])
    func aCapsLockPressedAsTheKeysComeBackStays(on: Bool) throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.capsLock = on
        lock.lock()
        let hold = try #require(fake.holds.first)
        var restoredBefore: Bool?
        hold.letsGo = {
            restoredBefore = fake.capsLock
            fake.capsLock = !on
        }
        fake.capsLock = !on
        lock.unlock()
        #expect(restoredBefore == on)
        #expect(fake.capsLock == !on)
    }

    @Test(arguments: [true, false])
    func aCapsLockPressedAfterTheKeysCameBackStays(on: Bool) throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.capsLock = on
        lock.lock()
        try #require(fake.holds.first).works = false
        fake.capsLock = !on
        lock.check()
        #expect(lock.stage == .refused(.system))
        #expect(fake.capsLock == !on)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification])
    func sleepingOrLeavingTakesTheRefusalAway(_ name: Notification.Name) async throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        fake.password = true
        lock.lock()
        #expect(lock.stage == .refused(.passwordField))
        NSWorkspace.shared.notificationCenter.post(name: name, object: nil)
        for _ in 0..<50 where lock.stage != .off { try await Task.sleep(for: .milliseconds(20)) }
        #expect(lock.stage == .off)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification])
    func sleepingOrLeavingUnlocks(_ name: Notification.Name) async throws {
        let fake = FakeMac(), lock = KeyboardLock(mac: fake.mac)
        lock.lock()
        NSWorkspace.shared.notificationCenter.post(name: name, object: nil)
        for _ in 0..<50 where lock.stage != .off { try await Task.sleep(for: .milliseconds(20)) }
        #expect(lock.stage == .off)
        #expect(try #require(fake.holds.first).letGone == 1)
    }

    @Test func theLightCrossesTheKeysAsTheLockIsPressedAndIsGoneOnceItIsOpen() throws {
        let keys = KeyboardLockPicture.keys
        let first = try #require(keys.min { $0.midX < $1.midX }), last = try #require(keys.max { $0.midX < $1.midX })
        #expect(keys.allSatisfy { KeyboardLockPicture.light(on: $0, pressed: 0, opened: 0) == 0 })
        #expect(KeyboardLockPicture.light(on: first, pressed: 0.5, opened: 0) == 1)
        #expect(KeyboardLockPicture.light(on: last, pressed: 0.5, opened: 0) == 0)
        #expect(keys.allSatisfy { KeyboardLockPicture.light(on: $0, pressed: 1, opened: 0) > 0.8 })
        #expect(keys.allSatisfy { KeyboardLockPicture.light(on: $0, pressed: 1, opened: 1) == 0 })
        #expect(KeyboardLockPicture.shackleSwing(opened: 0) == 1)
        #expect(KeyboardLockPicture.shackleSwing(opened: 1) == -1)
    }

    @Test func theKeysStayInsideTheKeyboardAndApart() {
        let keys = KeyboardLockPicture.keys
        #expect(keys.allSatisfy { KeyboardLockPicture.keyboard.insetBy(dx: 5, dy: 5).contains($0) })
        for (index, key) in keys.enumerated() {
            #expect(!keys[(index + 1)...].contains { $0.intersects(key) })
        }
    }
}
