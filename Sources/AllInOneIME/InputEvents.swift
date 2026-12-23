import CoreGraphics
import Foundation

enum InputEvents {
    static let buttons: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
                                         .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged]

    static func used(_ kinds: [CGEventType], within seconds: TimeInterval) -> Bool {
        kinds.contains { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < seconds }
    }
}
