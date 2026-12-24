import Combine

@MainActor
public final class HoverOpening: ObservableObject {
    public enum Place: Sendable { case icon, popover }

    public static let opensAfter: Duration = .milliseconds(150)
    public static let closesAfter: Duration = .milliseconds(250)

    @Published public var open = false {
        didSet { if !open { under.remove(.popover) } }
    }

    private var under: Set<Place> = []
    private var change: Task<Void, Never>?
    private let wait: @MainActor (Duration) async -> Void

    public init(wait: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }) {
        self.wait = wait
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
        open = true
    }

    public func leave() {
        change?.cancel()
        under = []
        open = false
    }
}
