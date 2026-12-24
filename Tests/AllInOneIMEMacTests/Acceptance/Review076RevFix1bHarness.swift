enum Review076RevFix1bHarness {
    static let swift = #"""

@MainActor
extension RevA {
    static let lunch = "Lunch tomorrow?", lunchReply = "Lunch tomorrow?\nSure!"

    /// `fix1b:<chromium|wechat>:<typeout|plain>:<ax|noax>:<hello|sure>`: a result of a command picked with ⏎ on a
    /// selection: `~hello` (Slack's "hello wrold" replaced by "Hello, world.") or `~sure` (WeChat's "Lunch tomorrow?"
    /// kept, "\\nSure!" after it).
    static func fix1b(_ parts: [String]) {
        let (app, handling) = kind(parts[1])
        let reply = parts[4] == "sure"
        make(app: app, handling: handling, text: reply ? lunch : selected, typeOut: parts[2] == "typeout", accessibility: parts[3] == "ax")
        command(parts[4])
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        let appends = parts[1].hasPrefix("appends-")
        if appends { pump(30) { LearnedShared.store.selectionOff(in: field.app) } }
        settle(from: before, expecting: reply ? (parts[2] == "typeout" && parts[3] == "noax" ? lunch : "") + lunchReply : (appends ? selected : "") + "Hello, world.")
    }

    /// `late:<shiftleft|letter>:<11|300>:<typeout|plain>`: in WeChat with Accessibility, `~bold` ⏎ on a selection of 11
    /// or 300 characters, the field following the Shift+← keys late; while the result waits, keys come as the app hands
    /// them over (no marker, long after the 2 s the keys posted are known: `PostedKeys.window`): a few Shift+←, or a
    /// letter.
    static func late(_ parts: [String]) {
        let count = Int(parts[2]) ?? 11
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(count))
        make(app: weChat, handling: .weChat, text: text, typeOut: parts[3] == "typeout")
        follow = parts[1] == "letter" ? .held : .late
        command("bold")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey, turnsRunLoop: false)
        pumpUntilTheResultWaits()
        say("beforeKeys", "\(RevAField.shown(field.selection))|waiting \(controller.pendingReplace != nil)")
        if parts[1] == "letter" {
            press("a", SelfTest.keyCodes["a"] ?? 0)
            releaseHeldKeys()
            outlastTheWait(for: count)
        } else if parts[1] == "none" {
            say("waitingAfterShiftLeft", controller.pendingReplace != nil)
        } else {
            for index in 0..<5 {
                if index > 0 { pump(0.1) }
                press("\u{F702}", VirtualKey.left, .shift)
                say("waitingAfterShiftLeft", controller.pendingReplace != nil)
            }
        }
        say("textLength", text.utf16.count)
        settle(from: before, expecting: parts[1] == "letter" ? text + "a" : "**\(text)**")
    }
}
"""#
}
