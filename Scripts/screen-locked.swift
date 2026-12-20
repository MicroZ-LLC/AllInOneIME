import CoreGraphics

let session = CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
let locked = (session["CGSSessionScreenIsLocked"] as? Bool) ?? false
let onConsole = (session["kCGSSessionOnConsoleKey"] as? Bool) ?? false
print(locked || !onConsole ? "locked" : "unlocked")
