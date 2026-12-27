import Combine
import Foundation

@MainActor
public final class HoverOpening: ObservableObject {
    public enum Place: Sendable { case icon, popover }

    public static let opensAfter: Duration = .milliseconds(400)
    public static let closesAfter: Duration = .milliseconds(250)
    public static let staysClosed: TimeInterval = 0.3

    @Published public var open = false {
        didSet {
            guard !open else { return }
            under.remove(.popover)
            if oldValue { closedAt = uptime() }
        }
    }

    private var under: Set<Place> = []
    private var change: Task<Void, Never>?
    private var closedAt = -TimeInterval.infinity
    private let wait: @MainActor (Duration) async -> Void
    private let uptime: @MainActor () -> TimeInterval

    public init(
        wait: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        uptime: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        (self.wait, self.uptime) = (wait, uptime)
    }

    public func pointer(over place: Place, _ inside: Bool) {
        if inside { under.insert(place) } else { under.remove(place) }
        change?.cancel()
        let opens = !under.isEmpty
        guard opens != open else { return }
        change = Task { [weak self, wait] in
            await wait(opens ? Self.opensAfter : Self.closesAfter)
            if !Task.isCancelled { self?.open = opens }
        }
    }

    public func show() {
        change?.cancel()
        if uptime() - closedAt >= Self.staysClosed { open = true }
    }

    public func leave() {
        change?.cancel()
        under = []
        open = false
    }
}
