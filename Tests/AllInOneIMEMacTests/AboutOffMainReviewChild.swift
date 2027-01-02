enum AboutOffMainReviewChild {
    static let ways = #"""

    import UserNotifications

    extension P2 {
        final class SourceLooks: @unchecked Sendable {
            private let answers: [Bool]
            private let started = Locked(initialState: 0)

            init(_ answers: [Bool]) { self.answers = answers }

            var count: Int { started.withLock { $0 } }

            func check() -> InputSourceCheck {
                InputSourceCheck(id: "com.example.allinoneime.about", state: {
                    let look = self.started.withLock { count -> Int in
                        count += 1
                        return count
                    }
                    return InputSourceState(registered: true, enabled: self.answers[min(look - 1, self.answers.count - 1)])
                }, register: {})
            }
        }

        static func sourceStatus(_ looks: SourceLooks) -> InputSourceStatus {
            let status = InputSourceStatus.shared
            status.isInstalled = true
            status.check = looks.check()
            status.enabled = {}
            return status
        }

        static func reopenBeforeFirstShown(moved: Bool) {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            var config = Config.default
            config.uiLanguage = "en"
            write(config, to: home.appendingPathComponent("config.json"))
            let status = sourceStatus(SourceLooks([false]))
            var pages: [String] = []
            NotificationCenter.default.addObserver(forName: .allInOneIMEShowSettingsPage, object: nil, queue: nil) { note in
                pages.append(note.userInfo?["page"] as? String ?? "?")
            }
            let updates = UpdateController.shared
            say("undecided", updates.firstShown == nil)
            _ = IMEAppDelegate.shared.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            pump(0.3)
            say("shownAtOnce", SettingsWindow.shared.isVisible)
            if moved {
                updates.decideFirstShown(after: UpdateResult(from: "0.7.1", to: SystemIdentity.since, ok: true))
                status.refresh(appActive: false)
                say("decided", pump(5) { updates.firstShown != nil })
            } else {
                updates.decideFirstShown(after: nil)
                say("decided", updates.firstShown != nil)
            }
            say("shown", pump(5) { SettingsWindow.shared.isVisible })
            pump(0.5)
            say("first", updates.firstShown.map { "\($0)" } ?? "none")
            say("pages", pages.joined(separator: " "))
        }

        static func reopenOnceDecided() {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            var config = Config.default
            config.uiLanguage = "en"
            write(config, to: home.appendingPathComponent("config.json"))
            UpdateController.shared.firstShown = .inputSourceStep
            _ = IMEAppDelegate.shared.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            say("shownAtOnce", SettingsWindow.shared.isVisible)
        }

        final class Click: UNNotificationResponse, @unchecked Sendable {
            final class Shown: UNNotification, @unchecked Sendable {
                override var request: UNNotificationRequest {
                    let content = UNMutableNotificationContent()
                    content.userInfo = [ScriptTasks.resultKey: "gone.txt"]
                    return UNNotificationRequest(identifier: "click", content: content, trigger: nil)
                }
            }

            override var notification: UNNotification { Self.decoded(Shown.self) ?? super.notification }
            override var actionIdentifier: String { UNNotificationDefaultActionIdentifier }

            static func decoded<Told: NSObject & NSCoding>(_ told: Told.Type) -> Told? {
                let empty = NSKeyedArchiver(requiringSecureCoding: false)
                return (try? NSKeyedUnarchiver(forReadingFrom: empty.encodedData)).flatMap { Told(coder: $0) }
            }
        }

        static func reopenAfterClick() {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            var config = Config.default
            config.uiLanguage = "en"
            write(config, to: home.appendingPathComponent("config.json"))
            UpdateController.shared.firstShown = .nothing
            guard let click = Click.decoded(Click.self) else { return say("clicked", "no click") }
            var handled = false
            let center = unsafeBitCast(NSObject(), to: UNUserNotificationCenter.self)
            AgentMonitor.shared.userNotificationCenter(center, didReceive: click) { handled = true }
            say("clicked", pump(5) { handled })
            _ = IMEAppDelegate.shared.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            say("shownByClick", SettingsWindow.shared.isVisible)
            _ = IMEAppDelegate.shared.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            say("shownNext", SettingsWindow.shared.isVisible)
        }

        static func addedWhenBack(active: Bool) {
            _ = NSApplication.shared
            let looks = SourceLooks([false, true])
            let status = sourceStatus(looks)
            status.isAppActive = { active }
            var told = 0
            status.whenAdded = { told += 1 }
            status.refresh(appActive: false)
            say("notAdded", pump(5) { status.needsAdding })
            status.refresh(appActive: true)
            say("added", pump(5) { !status.needsAdding })
            pump(0.2)
            say("told", told)
            say("looks", looks.count)
        }

        static func aboutReview(_ way: String) -> Bool {
            switch way {
            case "reopen-undecided-step": reopenBeforeFirstShown(moved: true)
            case "reopen-undecided-nothing": reopenBeforeFirstShown(moved: false)
            case "reopen-decided": reopenOnceDecided()
            case "reopen-after-click": reopenAfterClick()
            case "added-while-away": addedWhenBack(active: false)
            case "added-while-back": addedWhenBack(active: true)
            default: return false
            }
            return true
        }
    }
    """#
}
