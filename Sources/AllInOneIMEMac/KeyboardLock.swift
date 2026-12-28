import AppKit
import Combine

@MainActor
public final class KeyboardLock: ObservableObject {
    public enum Refusal: Equatable, Sendable {
        case accessibility
        case passwordField
        case system
    }

    public enum Stage: Equatable, Sendable {
        case off
        case locked(secondsLeft: Int)
        case refused(Refusal)
    }

    public struct Mac {
        public var allowsAccessibility: @MainActor () -> Bool
        public var guardsPassword: @MainActor () -> Bool
        public var holdKeys: @MainActor () -> (any KeyHold)?
        public var watchForHangs: @MainActor () -> any HangWatching
        public var capsLockIsOn: @MainActor () -> Bool
        public var setCapsLock: @MainActor (Bool) -> Void
        public var uptime: @MainActor () -> TimeInterval

        public init(allowsAccessibility: @escaping @MainActor () -> Bool, guardsPassword: @escaping @MainActor () -> Bool,
                    holdKeys: @escaping @MainActor () -> (any KeyHold)?, watchForHangs: @escaping @MainActor () -> any HangWatching,
                    capsLockIsOn: @escaping @MainActor () -> Bool, setCapsLock: @escaping @MainActor (Bool) -> Void,
                    uptime: @escaping @MainActor () -> TimeInterval) {
            (self.allowsAccessibility, self.guardsPassword) = (allowsAccessibility, guardsPassword)
            (self.holdKeys, self.watchForHangs) = (holdKeys, watchForHangs)
            (self.capsLockIsOn, self.setCapsLock, self.uptime) = (capsLockIsOn, setCapsLock, uptime)
        }
    }

    public nonisolated static let limit: TimeInterval = 300
    public nonisolated static let pressToUnlock: TimeInterval = 3
    nonisolated static let refusalShows: TimeInterval = 30
    private static let checkEvery: TimeInterval = 1

    @Published public private(set) var stage = Stage.off

    private let mac: Mac
    private var hold: (any KeyHold)?
    private var endsAt: TimeInterval = 0
    private var capsLockWasOn = false
    private var timer: Timer?
    private var leaving: LeavingTheMac?
    private var hangWatch: (any HangWatching)?

    public init(mac: Mac) { self.mac = mac }

    public func lock() {
        guard hold == nil else { return }
        watch()
        if let refusal = refusal() { return refuse(refusal) }
        capsLockWasOn = mac.capsLockIsOn()
        guard let hold = mac.holdKeys() else { return refuse(.system) }
        self.hold = hold
        endsAt = mac.uptime() + Self.limit
        tellHangWatch()
        stage = .locked(secondsLeft: Int(Self.limit))
    }

    public func unlock() {
        guard stage != .off else { return }
        letGo(andSay: .off)
        leaving = nil
    }

    public func coverIsGone() {
        timer?.invalidate()
        hangWatch?.end()
        (timer, hangWatch) = (nil, nil)
    }

    private func watch() {
        leaving = leaving ?? LeavingTheMac { [weak self] in self?.unlock() }
        guard timer == nil else { return }
        hangWatch = mac.watchForHangs()
        let timer = Timer(timeInterval: Self.checkEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func check() {
        guard stage != .off else { return tellHangWatch() }
        let left = endsAt - mac.uptime()
        guard left > 0 else { return unlock() }
        guard let hold else { return tellHangWatch() }
        if let refusal = refusal() { return refuse(refusal) }
        guard hold.goOn() else { return refuse(.system) }
        tellHangWatch()
        stage = .locked(secondsLeft: Int(left.rounded(.up)))
    }

    private func tellHangWatch() { hangWatch?.mainThreadIsAlive() }

    private func refuse(_ refusal: Refusal) {
        endsAt = mac.uptime() + Self.refusalShows
        letGo(andSay: .refused(refusal))
    }

    private func refusal() -> Refusal? {
        if !mac.allowsAccessibility() { return .accessibility }
        return mac.guardsPassword() ? .passwordField : nil
    }

    private func letGo(andSay next: Stage) {
        _ = hold?.goOn()
        tellHangWatch()
        stage = next
        guard let hold else { return }
        self.hold = nil
        let heldToTheEnd = hold.letGo()
        if heldToTheEnd, mac.capsLockIsOn() != capsLockWasOn { mac.setCapsLock(capsLockWasOn) }
    }
}

private final class LeavingTheMac {
    private static let screenLocked = Notification.Name("com.apple.screenIsLocked")
    private let workspace = NSWorkspace.shared.notificationCenter
    private let observers: [NSObjectProtocol]
    private let lockObserver: NSObjectProtocol

    init(_ left: @escaping @MainActor () -> Void) {
        let told: @Sendable (Notification) -> Void = { _ in MainActor.assumeIsolated { left() } }
        let names = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification]
        let center = workspace
        observers = names.map { center.addObserver(forName: $0, object: nil, queue: .main, using: told) }
        lockObserver = DistributedNotificationCenter.default().addObserver(forName: Self.screenLocked, object: nil, queue: .main, using: told)
    }

    deinit {
        observers.forEach(workspace.removeObserver)
        DistributedNotificationCenter.default().removeObserver(lockObserver)
    }
}
