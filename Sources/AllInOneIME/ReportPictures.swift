import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ScreenCaptureKit

@MainActor
enum ReportPictures {
    private static var kept: NSBitmapImageRep?
    private static var taking: Task<Void, Never>?
    private static var copyReport = 0
    private static var waiting: (@MainActor () -> Void)?
    private static var waitingReport = 0
    private static let takingWait: TimeInterval = 2
    static var screenRecording: () -> Bool = { CGPreflightScreenCaptureAccess() }
    static var takeWindow: @MainActor (pid_t) async throws -> Data? = { try await frontWindow(of: $0) }
    static var pasteboard = NSPasteboard.general

    static func keepPanel() {
        kept = nil
        let panel = CandidatePanel.shared
        guard panel.isVisible, let view = panel.contentView, let rep = picture(of: view) else { return }
        kept = rep
    }

    static func availability(typed: Bool) -> ReportScreenshot {
        if typed, kept != nil { return .panel }
        return screenRecording() ? .window : .notAllowed
    }

    static func copy(panel: Bool, app: pid_t?) {
        defer { kept = nil }
        copyReport += 1
        let report = copyReport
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

    static func copyOwnWindow(_ view: NSView?) {
        copyReport += 1
        guard let png = view.flatMap({ picture(of: $0) })?.representation(using: .png, properties: [:]) else {
            return log.notice("@reportissue (Settings): no picture of the window")
        }
        put(png, what: "the Settings window")
    }

    static func whenTaken(_ open: @escaping @MainActor () -> Void) {
        guard let task = taking else { return open() }
        openWaiting()
        waitingReport += 1
        let report = waitingReport
        (taking, waiting) = (nil, open)
        Task { @MainActor in
            await task.value
            openWaiting(report)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + takingWait) { MainActor.assumeIsolated { openWaiting(report) } }
    }

    private static func openWaiting(_ report: Int? = nil) {
        guard report == nil || report == waitingReport else { return }
        let open = waiting
        waiting = nil
        open?()
    }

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

    private static func picture(of view: NSView) -> NSBitmapImageRep? {
        guard !view.bounds.isEmpty, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private static func put(_ png: Data, what: String) {
        if !ClipboardHistoryShared.isolated { ClipboardHistoryShared.tick() }
        let copied = WeekStatsShareImage.put(png, on: pasteboard)
        log.notice("@reportissue: \(what, privacy: .public) \(copied ? "copied" : "not copied", privacy: .public) (\(png.count) bytes)")
    }
}
