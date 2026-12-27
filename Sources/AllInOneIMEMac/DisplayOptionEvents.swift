import AppKit

final class DisplayOptionEvents {
    private let center = NSWorkspace.shared.notificationCenter
    private let observer: NSObjectProtocol

    init(_ changed: @escaping @MainActor () -> Void) {
        observer = center.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) {
            _ in
            MainActor.assumeIsolated { changed() }
        }
    }

    deinit { center.removeObserver(observer) }
}
