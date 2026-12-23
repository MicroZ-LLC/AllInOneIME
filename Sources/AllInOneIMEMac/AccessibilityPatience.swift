import ApplicationServices
import Foundation

public enum AccessibilityPatience {
    public static let pause: TimeInterval = 0.1

    public static func ask<Value>(by deadline: TimeInterval, now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                                  wait: (TimeInterval) -> Void, _ question: () -> (AXError, Value?)) -> Value? {
        while now() < deadline {
            let (error, value) = question()
            guard error == .cannotComplete, now() + pause < deadline else { return value }
            wait(pause)
        }
        return nil
    }
}
