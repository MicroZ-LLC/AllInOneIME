import AllInOneIMECore
import AppKit
import InputMethodKit

/// What takes the user away from the Mac with no field told of it: the session switched away from, the displays or the
/// Mac asleep (NSWorkspace's), the screen locked (as the system tells every process, `distributed`). A draft kept for
/// its field goes then (`DraftKeeper`), and so does a recording (`AllInOneIMEInputController.watchAway`).
enum MacAway {
    /// Observes each of them on the main queue: `away` is told which.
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
    /// `watchAway`'s observers, made once.
    @MainActor private static var awayObservers: [NSObjectProtocol] = []

    /// The user going away from the Mac (`MacAway`) stops a recording, held or hands-free, in the field typed in
    /// (`activeController`), as the focus leaving does (`InputSession.userAway`): the microphone released, nothing heard
    /// goes in, now or later; no limit of time or silence ends one otherwise. Watched from the first activation, with the
    /// clicks (`watchPointerDowns`), where the screen locked is told (`DraftKeeper.readers.distributed`).
    @MainActor
    func watchAway() {
        guard Self.awayObservers.isEmpty else { return }
        Self.awayObservers = MacAway.observe(distributed: DraftKeeper.shared.readers.distributed) { why in
            guard let field = AllInOneIMEInputController.activeController, field.composer.voice.isListening else { return }
            log.notice("\(why, privacy: .public): the recording stops")
            field.apply(field.session.userAway(), client: field.client())
        }
    }
}
