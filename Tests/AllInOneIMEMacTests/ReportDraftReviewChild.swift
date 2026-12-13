// The ways of ReportDraftReviewControllerTests in the child process of Review076SecondPassChild (compiled into it after
// key sync's, and asked by that suite's dispatch for a way none of the others knows): what the second review of
// `@reportissue`'s draft (PR #307) found in the input method's own code. Settings' sheet started for the app in front,
// two reports' pages each waiting for its own front window, and (the third review) the input menu's report in a field
// only where the controller typed in last has a client. Nothing is sent: no key in the keychain (in memory), the
// provider's address this Mac's.

enum ReportDraftReviewChild {
    static let ways = #"""

    /// The new-issue pages opened, in order, and whether the second report's window was on the clipboard by then.
    @MainActor
    final class ReportPages {
        var opened: [String] = []
        var secondTaken = false
    }

    extension P2 {
        /// Settings' sheet started for `app` (the input menu's, where no text field is being typed in: the app in front),
        /// a bank's app with No AI, then an app without: whether the AI was asked, and the facts the report lists.
        static func reportSheetForApp() {
            var config = Config.default
            config.uiLanguage = "en"
            config.ai = .provider(.openai)
            config.openai.baseURL = "http://127.0.0.1:9/v1"  // never asked (no key): nothing leaves the Mac
            config.appProfiles = ["com.example.bank": AppProfile(noAI: true)]
            write(config, to: home.appendingPathComponent("config.json"))
            let draft = SettingsReportDraft.shared
            for (name, app) in [("noAI", "com.example.bank"), ("allowed", "com.example.notes")] {
                draft.start(config: config, frontApp: app)
                say("\(name)Asked", draft.isWriting)
                say("\(name)Facts", draft.report?.facts.joined(separator: "|") ?? "none")
                draft.cancel()
            }
            say("secureInput", SecureInput.isOn)
        }

        /// Two reports, each with no panel (the front window taken: `ReportPictures.taking`, `whenTaken`): the first's
        /// window taken in `first` seconds, the second started `gap` seconds after it, its window taken in 0.8 s. Told:
        /// the pages opened, "second-early" for the second's opened before its window was taken.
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

        /// The input menu's "Report an Issue…" (`reportIssue`) on a controller activated in a field (`activateServer`),
        /// `field` its client then (nil: none, as `activateServer(nil)` leaves it); `active`: still the one typed in last,
        /// else another controller activated since (its own client, this one's stale). Told: whether it is the active one,
        /// whether the panel's draft started (the composer's) and whether Settings' sheet's did.
        static func reportMenu(active: Bool, field: P2Field?) {
            _ = NSApplication.shared
            SettingsModel.looksUpKeys = false
            UpdateController.shared.checksInBackground = false  // a field's activation asks allinoneime.com nothing
            make()
            var config = controller.services.loadSettings()
            config.uiLanguage = "en"
            config.ai = .provider(.openai)
            config.openai.baseURL = "http://127.0.0.1:9/v1"  // never asked (no key): nothing leaves the Mac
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

        static func reportDraftReview(_ way: String) -> Bool {
            switch way {
            case "report-sheet-for-app": reportSheetForApp()
            case "report-menu-in-field": reportMenu(active: true, field: P2Field())
            // The third review: the controller typed in last, no client now (activated with none).
            case "report-menu-no-client": reportMenu(active: true, field: nil)
            case "report-menu-not-active": reportMenu(active: false, field: P2Field())
            // The first's page opened (its window taken), its 2 s wait still to end when the second starts.
            case "report-pages-wait-ends": reportPagesWaiting(first: 0.2, gap: 1.5)
            // The first's page opened at its 2 s, its window taken only after the second started.
            case "report-pages-taken-late": reportPagesWaiting(first: 2.5, gap: 2.2)
            default: return false
            }
            return true
        }
    }
    """#
}
