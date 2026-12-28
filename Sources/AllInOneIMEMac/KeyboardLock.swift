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
        public var capsLockIsOn: @MainActor () -> Bool
        public var setCapsLock: @MainActor (Bool) -> Void
        public var uptime: @MainActor () -> TimeInterval

        public init(allowsAccessibility: @escaping @MainActor () -> Bool, guardsPassword: @escaping @MainActor () -> Bool,
                    holdKeys: @escaping @MainActor () -> (any KeyHold)?, capsLockIsOn: @escaping @MainActor () -> Bool,
                    setCapsLock: @escaping @MainActor (Bool) -> Void, uptime: @escaping @MainActor () -> TimeInterval) {
            (self.allowsAccessibility, self.guardsPassword, self.holdKeys) = (allowsAccessibility, guardsPassword, holdKeys)
            (self.capsLockIsOn, self.setCapsLock, self.uptime) = (capsLockIsOn, setCapsLock, uptime)
        }
    }

    public nonisolated static let limit: TimeInterval = 300
    public nonisolated static let pressToUnlock: TimeInterval = 3
    private static let checkEvery: TimeInterval = 1

    @Published public private(set) var stage = Stage.off

    private let mac: Mac
    private var hold: (any KeyHold)?
    private var endsAt: TimeInterval = 0
    private var capsLockWasOn = false
    private var timer: Timer?
    private var leaving: LeavingTheMac?

    public init(mac: Mac) { self.mac = mac }

    public func lock() {
        guard hold == nil else { return }
        if let refusal = refusal() { return stage = .refused(refusal) }
        capsLockWasOn = mac.capsLockIsOn()
        guard let hold = mac.holdKeys() else { return stage = .refused(.system) }
        self.hold = hold
        endsAt = mac.uptime() + Self.limit
        leaving = LeavingTheMac { [weak self] in self?.unlock() }
        let timer = Timer(timeInterval: Self.checkEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        check()
    }

    public func unlock() {
        letGo()
        if stage != .off { stage = .off }
    }

    func check() {
        guard let hold else { return }
        if let refusal = refusal() {
            letGo()
            return stage = .refused(refusal)
        }
        let left = endsAt - mac.uptime()
        guard left > 0 else { return unlock() }
        hold.goOn()
        stage = .locked(secondsLeft: Int(left.rounded(.up)))
    }

    private func refusal() -> Refusal? {
        if !mac.allowsAccessibility() { return .accessibility }
        return mac.guardsPassword() ? .passwordField : nil
    }

    private func letGo() {
        guard let hold else { return }
        hold.letGo()
        self.hold = nil
        timer?.invalidate()
        (timer, leaving) = (nil, nil)
        if mac.capsLockIsOn() != capsLockWasOn { mac.setCapsLock(capsLockWasOn) }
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
