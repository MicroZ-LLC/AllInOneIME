import CoreGraphics
import Foundation

let modifiers: [(code: CGKeyCode, name: String)] = [
    (54, "right Command"), (55, "Command"), (56, "Shift"), (58, "Option"), (59, "Control"),
    (60, "right Shift"), (61, "right Option"), (62, "right Control"),
]

func held() -> [(code: CGKeyCode, name: String)] {
    modifiers.filter { CGEventSource.keyState(.hidSystemState, key: $0.code) }
}

let stuck = held()
guard !stuck.isEmpty else { exit(0) }
for key in stuck {
    CGEvent(keyboardEventSource: nil, virtualKey: key.code, keyDown: false)?.post(tap: .cghidEventTap)
}
Thread.sleep(forTimeInterval: 0.3)
let left = held()
let names = stuck.map(\.name).joined(separator: ", ")
guard !left.isEmpty else {
    print("held-modifiers: \(names) stood as pressed on this Mac and was let go: a test or a script pressed it and never let it go")
    exit(0)
}
let prefix = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" ? "::error::" : ""
print("\(prefix)held-modifiers: \(left.map(\.name).joined(separator: ", ")) stands as pressed on this Mac, so keys that tests send arrive as shortcuts and many fail. Press and let go that key on its keyboard, then start again")
exit(1)
