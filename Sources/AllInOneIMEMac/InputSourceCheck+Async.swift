import Carbon
import Foundation

extension InputSourceCheck {
    @MainActor
    public func isEnabled(completion: @escaping @MainActor (Bool) -> Void) {
        looks.ask(self, completion)
    }

    public static func system(id: String, bundle: URL?) -> InputSourceCheck {
        InputSourceCheck(
            id: id, state: { state(of: id) },
            register: {
                guard let bundle, onMain({ TISRegisterInputSource(bundle as CFURL) == noErr }) else { return }
                let deadline = Date().addingTimeInterval(2)
                // swiftlint:disable:next blocking_call - the check's queue or the identity cleanup's
                while onMain({ source(id) == nil }), Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            })
    }

    static func onMain<T>(_ body: () -> T) -> T {
        if Thread.isMainThread { return body() }
        // swiftlint:disable:next blocking_call - the check's queue or the identity cleanup's, never the main thread
        return DispatchQueue.main.sync(execute: body)
    }
}

@MainActor
final class InputSourceLooks {
    typealias Completion = @MainActor (Bool) -> Void

    private let queue = DispatchQueue(label: "com.allinoneime.input-source-check", qos: .userInitiated)
    private var running: [Completion]?
    private var next: (check: InputSourceCheck, completions: [Completion])?

    nonisolated init() {}

    func ask(_ check: InputSourceCheck, _ completion: @escaping Completion) {
        guard running != nil else { return start(check, [completion]) }
        next = (check, (next?.completions ?? []) + [completion])
    }

    private func start(_ check: InputSourceCheck, _ completions: [Completion]) {
        running = completions
        queue.async {
            let enabled = check.isEnabled()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.answered(enabled) }
            }
        }
    }

    private func answered(_ enabled: Bool) {
        let completions = running ?? []
        running = nil
        if let next {
            self.next = nil
            start(next.check, next.completions)
        }
        for completion in completions { completion(enabled) }
    }
}
