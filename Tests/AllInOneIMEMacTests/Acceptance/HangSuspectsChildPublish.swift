extension HangSuspectsChildSources {
    /// R5.1 to R5.3 and the default report: `OffMainPublishLog.watch` on models of the child's own (their types named
    /// only here, so that a type's name in a report is the report's doing), their changes sent on the main thread and on
    /// named threads of the child's. What the default report writes is read back from this process's unified log.
    static let publish = #"""
        import AllInOneIMEMac
        import AppKit
        import Combine

        final class HangSuspectsProbeModel: ObservableObject {
            @Published var shown = ""
        }

        final class HangSuspectsLoggedModel: ObservableObject {
            @Published var count = 0
        }

        /// The reports a watch made: each one's text, the thread it was made on, whether that was the main thread.
        final class HangReports: @unchecked Sendable {
            struct Report {
                var text: String
                var thread: String
                var onMain: Bool
            }
            private let all = HangBox<[Report]>([])

            func add(_ text: String) {
                let report = Report(text: text, thread: Thread.current.name ?? "", onMain: Thread.isMainThread)
                all.change { $0.append(report) }
            }

            var reports: [Report] { all.value }
            var said: String { reports.map { "[\($0.thread) main=\($0.onMain)] \($0.text.prefix(600))" }.joined(separator: " // ") }
        }

        /// The sending stack's mark: this function's name is in the stack of every change it sends. Its own stack (the
        /// symbols as this process resolves them) is handed back, to tell whether the name can be seen at all.
        @inline(never)
        func hangSuspectsOffMainSender(_ send: () -> Void) -> [String] {
            let own = Thread.callStackSymbols
            send()
            return own
        }

        @MainActor
        enum HangSuspectsPublishWay {
            static let marker = "AIO-HANG-SUSPECTS-MADE-UP-VALUE-4711"
            static let sender = "aio-hang-suspects-sender"

            static func run() {
                let reports = HangReports()
                let probe = HangSuspectsProbeModel()
                let publisher = probe.objectWillChange
                let watch = OffMainPublishLog.watch(probe, report: { reports.add($0) })

                // R5.1: changes on the main thread.
                probe.shown = marker
                for _ in 1...3 { publisher.send() }
                DispatchQueue.main.async { publisher.send() }
                hangSpin(0.4)
                hangResult("r5.1.mainThreadNotReported", reports.reports.isEmpty, "reported: \(reports.said)")

                // R5.2: one change off the main thread.
                let own = HangBox<[String]>([])
                let ran = hangOnThread(sender) { own.value = hangSuspectsOffMainSender { publisher.send() } }
                hangSpin(0.3)
                let first = reports.reports.first
                hangResult("r5.2.reported", ran && reports.reports.count == 1, "sender ran: \(ran); reported: \(reports.said)")
                hangResult("r5.2.onTheSendingThread", first.map { $0.thread == sender && !$0.onMain } ?? false,
                           "sent on \(sender); reported: \(reports.said)")
                hangResult("r5.2.typeName", first?.text.contains("HangSuspectsProbeModel") ?? false, "reported: \(reports.said)")
                let seen = own.value.contains { $0.contains("hangSuspectsOffMainSender") }
                hangResult("r5.2.sendingStack", seen && first?.text.contains("hangSuspectsOffMainSender") == true,
                           "the sender's own stack names it: \(seen) (\(own.value.prefix(3))); reported: \(reports.said)")
                hangResult("r5.4.noModelValues", first.map { !$0.text.contains(marker) } ?? false,
                           "the model held \(marker); reported: \(reports.said)")

                // R5.3: many more, one after another and at once on several threads: still one report.
                hangOnThread("aio-hang-suspects-more") {
                    for _ in 1...5 { publisher.send() }
                    DispatchQueue.concurrentPerform(iterations: 16) { _ in publisher.send() }
                }
                hangSpin(0.3)
                hangResult("r5.3.oncePerWatch", reports.reports.count == 1, "\(reports.reports.count) reports: \(reports.said)")
                // A watch of its own: once more (for it), however many follow; the first watch still once.
                let again = HangReports()
                let second = OffMainPublishLog.watch(probe, report: { again.add($0) })
                hangOnThread("aio-hang-suspects-again") {
                    DispatchQueue.concurrentPerform(iterations: 16) { _ in publisher.send() }
                    for _ in 1...5 { publisher.send() }
                }
                hangSpin(0.3)
                hangResult("r5.3.eachWatchOnce", again.reports.count == 1 && reports.reports.count == 1,
                           "first watch \(reports.reports.count), second \(again.reports.count): \(again.said)")

                // The default report: to the unified log.
                let since = Date().addingTimeInterval(-1)
                let logged = HangSuspectsLoggedModel()
                let loggedPublisher = logged.objectWillChange
                let third = OffMainPublishLog.watch(logged)
                hangOnThread("aio-hang-suspects-logged") { _ = hangSuspectsOffMainSender { loggedPublisher.send() } }
                let lines = HangSuspectsHarness.pollLog(since: since, seconds: 10) { lines in
                    lines.contains { $0.contains("HangSuspectsLoggedModel") }
                }
                let found = lines.contains { $0.contains("HangSuspectsLoggedModel") }
                hangResult("r5.defaultReportLogs", found,
                           "\(lines.count) lines logged since; the last: \(lines.suffix(5).map { String($0.prefix(300)) })")
                withExtendedLifetime((watch, second, third)) {}
            }
        }
        """#

    /// R5.4: the product's own watches. The models as the app makes them: Settings opened (its settings, their AWS
    /// profiles, the Assistant's checks, the coding packs) and closed, the start opened (fresh defaults) and closed; then
    /// a change of each sent off the main thread, and the unified log read for a report naming each model's type.
    static let watched = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import Combine
        import SwiftUI

        @MainActor
        enum HangSuspectsWatchedWay {
            static func hide(_ window: NSWindow?) {
                window?.alphaValue = 0
                window?.ignoresMouseEvents = true
            }

            static func run() {
                HangSuspectsHarness.offline()
                SettingsWindow.shared.show()
                hide(SettingsWindow.shared.window)
                hangSpin(2.5)
                SettingsWindow.shared.window?.close()
                hangSpin(0.5)
                StartWindow.show()
                let startWindow = NSApp.windows.first { $0.contentViewController is NSHostingController<StartView> }
                hide(startWindow)
                hangSpin(1.5)
                let start = (startWindow?.contentViewController as? NSHostingController<StartView>)?.rootView.model
                StartWindow.close()
                hangSpin(0.5)

                let settings = SettingsWindow.shared.settings
                let models: [(String, ObservableObjectPublisher?)] = [
                    ("SettingsModel", settings.objectWillChange),
                    ("AWSProfileModel", settings.aws.objectWillChange),
                    ("AssistantModel", AssistantModel.shared.objectWillChange),
                    ("CodingPackManager", CodingPackManager.shared.objectWillChange),
                    ("StartModel", start?.objectWillChange),
                ]
                let since = Date()
                for (name, publisher) in models {
                    guard let publisher else { continue }
                    hangOnThread("aio-hang-suspects-watched-\(name)") { publisher.send() }
                }
                let lines = HangSuspectsHarness.pollLog(since: since, seconds: 10) { lines in
                    models.allSatisfy { model in model.1 == nil || lines.contains { $0.contains(model.0) } }
                }
                for (name, publisher) in models {
                    let line = lines.first { $0.contains(name) }
                    hangResult("r5.4.watches.\(name)", publisher != nil && line != nil,
                               publisher == nil ? "no \(name): the start didn't open"
                                   : "nothing logged naming it; \(lines.count) lines logged since: \(lines.suffix(5).map { String($0.prefix(200)) })")
                }
            }
        }
        """#
}
