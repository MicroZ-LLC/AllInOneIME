import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ScreenCaptureKit

/// `@reportissue`'s screenshot on this Mac (0.7.8, `ReportPicture`): the candidate panel kept as it was when the command
/// trigger was typed (drawn from our own window: no permission needed), put on the clipboard on ⏎ just before the
/// new-issue page opens; with no panel then, the front window, only where screen recording is allowed already
/// (`CGPreflightScreenCaptureAccess`, which never asks), the page waiting for it (`whenTaken`). The previous clipboard
/// item is recorded into clipboard history first (`ClipboardHistoryShared.tick`). Nothing is written to disk; the kept
/// picture goes once used. Settings' sheet's report puts its picture of its own window through here too
/// (`copyOwnWindow`): every report's picture on the clipboard is counted in one place (`copyReport`).
@MainActor
enum ReportPictures {
    /// The panel as it was when the trigger was last typed; nil: it wasn't shown then.
    private static var kept: NSBitmapImageRep?
    /// The front window being taken (`copy`): the page opens once it is on the clipboard (`whenTaken`).
    private static var taking: Task<Void, Never>?
    /// Which report last put a picture (or none) on the clipboard, counted by every one of them (`copy`, and Settings'
    /// sheet's `copyOwnWindow`): an earlier report's window, taken late, isn't put over a later one's.
    private static var copyReport = 0
    /// The page waiting for it (`whenTaken`), opened once: when it's taken, or `takingWait` seconds on.
    private static var waiting: (@MainActor () -> Void)?
    /// Which report's page `waiting` is: an earlier report's window taken, or its wait over, opens no later one's.
    private static var waitingReport = 0
    /// The longest the page waits for the front window.
    private static let takingWait: TimeInterval = 2
    /// Whether screen recording is allowed already (`CGPreflightScreenCaptureAccess`, which never asks); a test's own.
    static var screenRecording: () -> Bool = { CGPreflightScreenCaptureAccess() }
    /// `app`'s front window as PNG (`frontWindow`); a test's: a picture of its own, when it says.
    static var takeWindow: @MainActor (pid_t) async throws -> Data? = { try await frontWindow(of: $0) }
    /// Where the pictures go: the clipboard; a test's: a pasteboard of its own.
    static var pasteboard = NSPasteboard.general

    /// The panel drawn as it is now, before the command list takes its place; nothing kept when it isn't shown.
    static func keepPanel() {
        kept = nil
        let panel = CandidatePanel.shared
        guard panel.isVisible, let view = panel.contentView, let rep = picture(of: view) else { return }
        kept = rep
    }

    /// What ⏎ would put on the clipboard, as the panel says it (`ReportScreenshot`).
    static func availability(typed: Bool) -> ReportScreenshot {
        if typed, kept != nil { return .panel }
        return screenRecording() ? .window : .notAllowed
    }

    /// The picture on the clipboard: the panel kept (`panel`: the report was started by typing its command), else the
    /// window in front of the app typed in (`app`, its process), as it is now.
    static func copy(panel: Bool, app: pid_t?) {
        defer { kept = nil }
        copyReport += 1
        let report = copyReport
        // The self-test's sessions (`ClipboardHistoryShared.isolated`): the user's clipboard is left alone.
        guard !ClipboardHistoryShared.isolated else { return log.notice("@reportissue: no screenshot in the self-test") }
        if panel, let png = kept?.representation(using: .png, properties: [:]) { return put(png, what: "the panel") }
        guard screenRecording() else { return log.notice("@reportissue: no screenshot (screen recording not allowed)") }
        guard let app else { return log.notice("@reportissue: no screenshot (no app in front)") }
        taking = Task { @MainActor in
            do {
                guard let png = try await takeWindow(app) else { return log.notice("@reportissue: no window to take") }
                guard report == copyReport else { return log.notice("@reportissue: an earlier report's window, not copied") }
                put(png, what: "the front window")
            } catch {
                log.error("@reportissue: the screenshot failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
    }

    /// Settings' sheet's report (`SettingsReportDraft.open`): `view`, our own window (no permission needed), on the
    /// clipboard as it is now. A report as `copy`'s are, counted with them: an earlier report's front window, taken
    /// late, isn't put over this one's picture, nor in its place where it has none.
    static func copyOwnWindow(_ view: NSView?) {
        copyReport += 1
        guard let png = view.flatMap({ picture(of: $0) })?.representation(using: .png, properties: [:]) else {
            return log.notice("@reportissue (Settings): no picture of the window")
        }
        put(png, what: "the Settings window")
    }

    /// `open` (the new-issue page) once the front window being taken is on the clipboard, at once when none is, and at
    /// most `takingWait` seconds later: opened first, the page comes in front of what is reported (in a browser typed in,
    /// its new tab would be taken instead).
    static func whenTaken(_ open: @escaping @MainActor () -> Void) {
        guard let task = taking else { return open() }
        openWaiting()  // a report's page still waiting from before: now
        waitingReport += 1
        let report = waitingReport
        (taking, waiting) = (nil, open)
        Task { @MainActor in
            await task.value
            openWaiting(report)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + takingWait) { MainActor.assumeIsolated { openWaiting(report) } }
    }

    /// The page waiting for the front window (`whenTaken`), opened if it still is; `report`: only if it is that report's.
    private static func openWaiting(_ report: Int? = nil) {
        guard report == nil || report == waitingReport else { return }
        let open = waiting
        waiting = nil
        open?()
    }

    /// The largest window `app` shows on screen at the normal level, drawn by ScreenCaptureKit, as PNG (made off the main
    /// thread: a whole window at the screen's scale takes a while to encode).
    private static func frontWindow(of app: pid_t) async throws -> Data? {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let windows = content.windows.filter { $0.owningApplication?.processID == app && $0.windowLayer == 0 && $0.isOnScreen }
        guard let window = windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else { return nil }
        let configuration = SCStreamConfiguration()
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        (configuration.width, configuration.height) = (Int(window.frame.width * scale), Int(window.frame.height * scale))
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window),
                                                               configuration: configuration)
        return await Task.detached(priority: .userInitiated) {
            NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        }.value
    }

    /// `view` drawn as it is now; nil: it has no size.
    private static func picture(of view: NSView) -> NSBitmapImageRep? {
        guard !view.bounds.isEmpty, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    /// `png` on the clipboard, what was there recorded into clipboard history first (as before any write of ours).
    private static func put(_ png: Data, what: String) {
        if !ClipboardHistoryShared.isolated { ClipboardHistoryShared.tick() }
        let copied = WeekStatsShareImage.put(png, on: pasteboard)
        log.notice("@reportissue: \(what, privacy: .public) \(copied ? "copied" : "not copied", privacy: .public) (\(png.count) bytes)")
    }
}
