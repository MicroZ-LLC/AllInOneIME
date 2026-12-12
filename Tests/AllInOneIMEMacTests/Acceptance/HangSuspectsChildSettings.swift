extension HangSuspectsChildSources {
    /// R2: Settings reacts only to its own window (or a sheet on it) becoming key. `SettingsWindow.concerns` asked of
    /// real windows (a sheet attached with `beginSheet`, a child window, another window and its sheet); then the real
    /// Settings window, offline, and `NSWindow.didBecomeKeyNotification` posted for other windows and for its own: what
    /// its handler reads is seen in the count of saved questions it shows (`SettingsModel.recentQuestions`, read again
    /// by the handler), the questions kept in a file of the child's home, made up.
    static let settings = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit

        @MainActor
        enum HangSuspectsSettingsWay {
            static func run() {
                HangSuspectsHarness.offline()
                concerns()
                handler()
            }

            static func sheet() -> NSWindow {
                let sheet = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled],
                                     backing: .buffered, defer: false)
                sheet.isReleasedWhenClosed = false
                return sheet
            }

            static func concerns() {
                let settings = hangInvisibleWindow(), other = hangInvisibleWindow(), child = hangInvisibleWindow()
                settings.orderFrontRegardless()
                other.orderFrontRegardless()
                let ownSheet = sheet(), otherSheet = sheet()
                settings.beginSheet(ownSheet)
                other.beginSheet(otherSheet)
                settings.addChildWindow(child, ordered: .above)
                let attached = hangSpin(3) { ownSheet.sheetParent === settings && otherSheet.sheetParent === other }
                hangResult("r2.setup.windows", attached && child.parent === settings && child.sheetParent == nil,
                           "sheets attached: \(attached), child window's parent is the settings window: \(child.parent === settings)")
                let yes: [(String, Any?, NSWindow?)] = [
                    ("the settings window", settings, settings),
                    ("a sheet attached to the settings window", ownSheet, settings),
                ]
                let no: [(String, Any?, NSWindow?)] = [
                    ("another window", other, settings),
                    ("a sheet attached to another window", otherSheet, settings),
                    ("a child window (not a sheet) of the settings window", child, settings),
                    ("no key window", nil, settings),
                    ("something not a window", NSObject(), settings),
                    ("a string", "AllInOneIME Settings", settings),
                    ("no settings window", settings, nil),
                    ("a sheet, no settings window", ownSheet, nil),
                    ("neither", nil, nil),
                    ("the settings window, another window asked about", settings, other),
                    ("its sheet, another window asked about", ownSheet, other),
                ]
                let wrongYes = yes.filter { !SettingsWindow.concerns(keyWindow: $0.1, settings: $0.2) }.map(\.0)
                let wrongNo = no.filter { SettingsWindow.concerns(keyWindow: $0.1, settings: $0.2) }.map(\.0)
                hangResult("r2.concerns.ownWindowAndItsSheets", wrongYes.isEmpty, "false for: \(wrongYes)")
                hangResult("r2.concerns.nothingElse", wrongNo.isEmpty, "true for: \(wrongNo)")
                settings.endSheet(ownSheet)
                other.endSheet(otherSheet)
                settings.removeChildWindow(child)
                for window in [ownSheet, otherSheet, child, other, settings] { window.orderOut(nil) }
                hangSpin(0.3)
            }

            /// Real key changes of the Settings window (or a sheet on it) while nothing is posted here: the handler may
            /// read then, so a read seen meanwhile proves nothing.
            final class Watch: @unchecked Sendable {
                var posting = false
                var genuine = 0
            }

            static var asked = 0
            static func askOne() {
                asked += 1
                QuestionHistoryStore.record(QuestionHistory.Entry(question: "Made-up question number \(asked)",
                                                                  answer: "A made-up answer", date: Date()))
            }

            static func handler() {
                let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("hang-suspects", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                QuestionHistoryStore.url = folder.appendingPathComponent("recent-questions.json")
                SettingsWindow.shared.show()
                guard let window = SettingsWindow.shared.window else {
                    return ["r2.handler.otherWindowsReadNothing", "r2.handler.ownWindowReads", "r2.handler.ownSheetReads"]
                        .forEach { hangResult($0, false, "Settings didn't open") }
                }
                window.alphaValue = 0
                window.ignoresMouseEvents = true
                hangSpin(2.5)
                let model = SettingsWindow.shared.settings
                let watch = Watch()
                let observer = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil,
                                                                      queue: nil) { note in
                    guard Thread.isMainThread, !watch.posting, let key = note.object as? NSWindow else { return }
                    MainActor.assumeIsolated {
                        if key === window || key.sheetParent === window { watch.genuine += 1 }
                    }
                }
                defer { NotificationCenter.default.removeObserver(observer) }
                func post(_ object: NSWindow) {
                    watch.posting = true
                    NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: object)
                    watch.posting = false
                    hangSpin(0.5)
                }

                // Another window, and a sheet attached to another window, become key: nothing is read.
                let other = hangInvisibleWindow(), otherSheet = sheet()
                other.orderFrontRegardless()
                other.beginSheet(otherSheet)
                hangSpin(1) { otherSheet.sheetParent === other }
                let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled],
                                    backing: .buffered, defer: false)
                panel.isReleasedWhenClosed = false
                var read: [String] = []
                var unsure: [String] = []
                for (name, object) in [("another window", other), ("a sheet of another window", otherSheet as NSWindow),
                                       ("a panel of its own", panel as NSWindow)] {
                    // Tried again (up to three times) when the Settings window really became key meanwhile.
                    var clean = false
                    for _ in 1...3 where !clean {
                        askOne()
                        let (before, genuine) = (model.recentQuestions, watch.genuine)
                        post(object)
                        guard watch.genuine == genuine else { continue }
                        clean = true
                        if model.recentQuestions != before {
                            read.append("\(name): \(before) → \(model.recentQuestions) saved questions shown")
                        }
                    }
                    if !clean { unsure.append(name) }
                }
                hangResult("r2.handler.otherWindowsReadNothing", read.isEmpty && unsure.isEmpty,
                           "read for: \(read); Settings itself kept becoming key while posting for: \(unsure)")

                // Its own window becomes key: read.
                askOne()
                let stored = QuestionHistoryStore.history.entries.count
                post(window)
                hangResult("r2.handler.ownWindowReads", model.recentQuestions == stored && stored > 0,
                           "\(model.recentQuestions) saved questions shown, \(stored) kept")

                // A sheet attached to it becomes key: read.
                askOne()
                let storedNow = QuestionHistoryStore.history.entries.count
                let ownSheet = sheet()
                window.beginSheet(ownSheet)
                let attached = hangSpin(2) { ownSheet.sheetParent === window }
                post(ownSheet)
                hangResult("r2.handler.ownSheetReads", attached && model.recentQuestions == storedNow,
                           "sheet attached: \(attached); \(model.recentQuestions) saved questions shown, \(storedNow) kept")
                window.endSheet(ownSheet)
                other.endSheet(otherSheet)
                for closing in [ownSheet, otherSheet, other, panel] { closing.orderOut(nil) }
                window.close()
                hangSpin(0.5)
            }
        }
        """#
}
