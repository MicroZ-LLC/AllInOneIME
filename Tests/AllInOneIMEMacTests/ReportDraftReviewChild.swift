enum ReportDraftReviewChild {
    static let ways = #"""

    @MainActor
    final class ReportPages {
        var opened: [String] = []
        var secondTaken = false
        var opens = false
        var late: (@MainActor @Sendable (Bool) -> Void)?
    }

    @MainActor
    final class ReportWindow {
        var released = false
        var taken = 0
        var done = false
    }

    extension P2 {
        static func reportSheetForApp() {
            var config = Config.default
            config.uiLanguage = "en"
            config.ai = .provider(.openai)
            config.openai.baseURL = "http://127.0.0.1:9/v1"
            config.appProfiles = ["com.example.bank": AppProfile(noAI: true)]
            write(config, to: home.appendingPathComponent("config.json"))
            let draft = SettingsReportDraft.shared
            SecureInput.probe = { nil }
            for (name, app) in [("noAI", "com.example.bank"), ("allowed", "com.example.notes")] {
                draft.start(config: config, frontApp: app)
                say("\(name)Ready", draft.canSend)
                say("\(name)Facts", draft.report?.facts.joined(separator: "|") ?? "none")
                draft.cancel()
            }
        }

        static func reportSheetSends() {
            var config = Config.default
            config.uiLanguage = "en"
            config.appProfiles = ["com.example.notes": AppProfile(noAI: true)]
            write(config, to: home.appendingPathComponent("config.json"))
            let sent = Locked<[ReportMessage]>(initialState: [])
            let draft = SettingsReportDraft.shared
            draft.deliver = { message in
                let count = sent.withLock { $0.append(message); return $0.count }
                if count == 1 { throw URLError(.notConnectedToInternet) }
                if count == 2 { throw ProviderError.http(provider: .hosted, status: 429, type: nil, message: "") }
            }
            SecureInput.probe = { nil }
            draft.start(config: config, frontApp: "com.example.notes")
            draft.words = "the panel is stuck"
            SecureInput.probe = { { 1 } }
            draft.send()
            say("secure", "\(draft.delivery)|\(draft.heldBySecureInput)|\(sent.withLock(\.count))")
            SecureInput.probe = { nil }
            var states: [String] = []
            for _ in 0..<3 {
                draft.send()
                draft.send()
                pump(5) { draft.delivery != .sending }
                states.append("\(draft.delivery)")
            }
            say("states", states.joined(separator: ","))
            say("sent", sent.withLock { "\($0.count)|\(Set($0.map(\.body)).count)|\($0[0].title)" })
            draft.cancel()
            say("cancelled", draft.report == nil && draft.words.isEmpty)
        }

        static func reportSheetOpensGitHub() {
            _ = NSApplication.shared
            var config = Config.default
            config.uiLanguage = "en"
            config.clipboardHistory = false
            config.appProfiles = ["com.example.notes": AppProfile(noAI: true)]
            write(config, to: home.appendingPathComponent("config.json"))
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            ReportPictures.pasteboard = pasteboard
            SecureInput.probe = { nil }
            let pages = ReportPages()
            let draft = SettingsReportDraft.shared
            draft.openPage = { url, finished in
                pages.opened.append(url.absoluteString)
                finished(pages.opens)
            }
            draft.start(config: config, frontApp: "com.example.notes")
            draft.words = "the panel is stuck"
            draft.open()
            say("failed", "\(draft.delivery)|\(draft.words)|\(draft.canSend)")
            SecureInput.probe = { { 1 } }
            draft.copy()
            say("copiedInSecureInput", pasteboard.string(forType: .string) ?? "nothing")
            SecureInput.probe = { nil }
            draft.copy()
            let copied = pasteboard.string(forType: .string) ?? ""
            say("copied", "\(copied.hasPrefix("the panel is stuck\n\n"))|\(copied.contains("com.example.notes"))")
            draft.start(config: config, frontApp: "com.example.notes")
            say("startedAgain", "\(draft.delivery)|\(draft.words)")
            pages.opens = true
            draft.open()
            say("opened", "\(draft.report == nil)|\(draft.words.isEmpty)")
            say("asked", "\(pages.opened.count)|\(Set(pages.opened).count)")
            draft.openPage = { _, finished in if pages.late == nil { pages.late = finished } }
            for words in ["the first report", "the second report"] {
                draft.cancel()
                draft.start(config: config, frontApp: "com.example.notes")
                draft.words = words
                draft.open()
            }
            pages.late?(true)
            say("late", "\(draft.delivery)|\(draft.words)")
            draft.cancel()
        }

        static func reportPagesWaiting(first: TimeInterval, gap: TimeInterval) {
            let pages = ReportPages()
            ReportPictures.taking = Task { @MainActor in try? await Task.sleep(for: .seconds(first)) }
            ReportPictures.whenTaken { pages.opened.append("first") }
            pump(gap)
            ReportPictures.taking = Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.8))
                pages.secondTaken = true
            }
            ReportPictures.whenTaken { pages.opened.append(pages.secondTaken ? "second" : "second-early") }
            pump(5) { pages.opened.count >= 2 }
            say("opened", pages.opened.joined(separator: ","))
        }

        static func reportMenu(active: Bool, field: P2Field?) {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            UpdateController.shared.checksInBackground = false
            make()
            var config = controller.services.loadSettings()
            config.uiLanguage = "en"
            config.ai = .provider(.openai)
            config.openai.baseURL = "http://127.0.0.1:9/v1"
            write(config, to: home.appendingPathComponent("config.json"))
            controller.services.loadSettings = { config }
            controller.applySettings()
            controller.activateServer(field)
            let other = AllInOneIMEInputController(server: nil, delegate: nil, client: nil)
            if !active { other?.activateServer(P2Field()) }
            controller.clientOverride = field
            controller.reportIssue(nil)
            pump(0.3)
            say("active", AllInOneIMEInputController.activeController === controller)
            say("panelDraft", controller.composer.isComposing)
            say("sheetDraft", SettingsReportDraft.shared.report != nil)
            SettingsReportDraft.shared.cancel()
        }

        static func reportWindowThenSheet() {
            _ = NSApplication.shared
            var config = Config.default
            config.clipboardHistory = false
            write(config, to: home.appendingPathComponent("config.json"))
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            ReportPictures.pasteboard = pasteboard
            ReportPictures.screenRecording = { true }
            let window = ReportWindow()
            let late = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 3, bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?
                .representation(using: .png, properties: [:])
            ReportPictures.takeWindow = { _ in
                while !window.released { try await Task.sleep(for: .milliseconds(20)) }
                window.taken += 1
                return late
            }
            func held() -> String {
                guard let png = pasteboard.data(forType: .png), let rep = NSBitmapImageRep(data: png) else { return "none" }
                return rep.pixelsWide == 3 ? "window" : "sheet"
            }
            func waitTaken() {
                window.done = false
                let task = ReportPictures.taking
                Task { @MainActor in
                    await task?.value
                    window.done = true
                }
                pump(5) { window.done }
            }
            window.released = true
            ReportPictures.copy(panel: false, app: getpid())
            waitTaken()
            say("alone", held())
            window.released = false
            ReportPictures.copy(panel: false, app: getpid())
            pump(0.2)
            ReportPictures.copyOwnWindow(NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 30)))
            say("sheet", held())
            window.released = true
            waitTaken()
            say("taken", window.taken)
            say("afterLateWindow", held())
        }

        static func reportDraftReview(_ way: String) -> Bool {
            switch way {
            case "report-sheet-for-app": reportSheetForApp()
            case "report-sheet-sends": reportSheetSends()
            case "report-sheet-opens-github": reportSheetOpensGitHub()
            case "report-menu-in-field": reportMenu(active: true, field: P2Field())
            case "report-menu-no-client": reportMenu(active: true, field: nil)
            case "report-menu-not-active": reportMenu(active: false, field: P2Field())
            case "report-pages-wait-ends": reportPagesWaiting(first: 0.2, gap: 1.5)
            case "report-pages-taken-late": reportPagesWaiting(first: 2.5, gap: 2.2)
            case "report-window-then-sheet": reportWindowThenSheet()
            default: return false
            }
            return true
        }
    }
    """#
}
