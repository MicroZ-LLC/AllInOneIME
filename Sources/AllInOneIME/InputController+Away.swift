import AllInOneIMECore
import AppKit
import InputMethodKit

enum MacAway {
    @MainActor
    static func observe(distributed: NotificationCenter,
                        _ away: @escaping @MainActor @Sendable (StaticString) -> Void) -> [NSObjectProtocol] {
        let tell: @Sendable (StaticString) -> @Sendable (Notification) -> Void = { why in
            { _ in MainActor.assumeIsolated { away(why) } }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        let asleep = [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.willSleepNotification].map {
            workspace.addObserver(forName: $0, object: nil, queue: .main, using: tell("the screen or the Mac sleeps"))
        }
        let locked = distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main,
                                             using: tell("the screen locked"))
        return asleep + [locked]
    }
}

extension AllInOneIMEInputController {
    @MainActor private static var awayObservers: [NSObjectProtocol] = []

    @MainActor
    func watchAway() {
        guard Self.awayObservers.isEmpty else { return }
        Self.awayObservers = MacAway.observe(distributed: DraftKeeper.shared.readers.distributed) { why in
            SharedKeptResults.store.clear()
            guard let field = AllInOneIMEInputController.activeController, field.composer.voice.isListening else { return }
            log.notice("\(why, privacy: .public): the recording stops")
            field.apply(field.session.userAway(), client: field.client())
        }
    }
}
