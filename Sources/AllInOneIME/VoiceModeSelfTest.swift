import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@available(macOS 26.0, *)
@MainActor
private final class StandInDictation: @preconcurrency Dictating {
    let id: Int
    private let hears: ModelDictation.Text
    private let ends: ModelDictation.Finish
    private(set) static var stopped = 0

    init(id: Int, hears: @escaping ModelDictation.Text, ends: @escaping ModelDictation.Finish) {
        (self.id, self.hears, self.ends) = (id, hears, ends)
    }

    func start(source: DictationSource) { hears("明天下午") }

    func stop() {
        Self.stopped += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [ends] in ends(.success("明天下午三点开会。")) }
    }

    func cancel() {}
}

private final class LosingClient: FakeTextClient {
    override func insertText(_ string: Any!, replacementRange: NSRange) {}
}

private final class PageWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var awake = 0
    private var readAsleep = 0
    private var waits = 0.0

    var patience: TimeInterval {
        get { lock.withLock { waits } }
        set { lock.withLock { waits = newValue } }
    }

    var isAwake: Bool { lock.withLock { awake > 0 } }
    var readsAsleep: Int { lock.withLock { readAsleep } }

    func read() { lock.withLock { readAsleep += awake > 0 ? 0 : 1 } }

    func keepAwake(while busy: @MainActor () -> Bool) async {
        lock.withLock { awake += 1 }
        defer { lock.withLock { awake -= 1 } }
        while await busy() { try? await Task.sleep(for: .milliseconds(20)) }
    }
}

extension SelfTest {
    static var voiceModeOnly: Bool { CommandLine.arguments.contains("--voice-mode-only") }

    static func voiceMode(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, in directory: URL, userConfig: Data?) -> Int32 {
        section("voice mode: on a recording or a stand-in, never the microphone")
        guard #available(macOS 26.0, *) else {
            skip("voice mode", "needs macOS 26")
            return summary()
        }
        let mode = VoiceModeController.shared, closed = UserDefaults.standard.object(forKey: VoiceModeController.closedKey)
        defer { UserDefaults.standard.set(closed, forKey: VoiceModeController.closedKey) }
        UserDefaults.standard.removeObject(forKey: VoiceModeController.closedKey)
        CandidatePanel.shared.alphaValue = 0
        controller.ensureEngine()
        let password = controller.passwordField
        let touched = mode.touched
        let readers = PageReaders.shared
        defer {
            (controller.passwordField, mode.touched) = (password, touched)
            PageReaders.shared = readers
        }
        readPage(field: nil, holds: nil)
        (controller.passwordField, mode.touched) = ({ false }, { _ in false })
        client.bundleIDOverride = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        controller.activateServer(client)
        mode.start()
        check(mode.panel == nil && !hasVoiceModeItem(controller), "with the trial off there is no bar and no menu item")
        tryVoiceMode(true)
        check(mode.panel?.isVisible == true && hasVoiceModeItem(controller), "turning the trial on shows the bar and its menu item")
        picture("1-idle", in: directory)
        testPointing(mode, in: directory)
        testFailing(mode, in: directory)
        useRecording(mode, in: directory)
        testPlacing(mode, client, in: directory)
        testPassword(mode, controller, client, in: directory)
        testKeeping(mode, controller, client, in: directory)
        testLosing(mode, controller, client, in: directory)
        testPage(mode, controller, client, in: directory)
        testPageStaysAwake(mode, in: directory)
        testPageIsLetGo(mode, controller, client)
        testNoField(mode, client, in: directory)
        tryVoiceMode(false)
        check(mode.panel == nil && !hasVoiceModeItem(controller), "turning the trial off takes both away")
        controller.deactivateServer(client)
        check((try? Data(contentsOf: Config.userURL)) == userConfig, "the user's config was left unchanged")
        return summary()
    }

    private static func testPointing(_ mode: VoiceModeController, in directory: URL) {
        guard let panel = mode.panel else { return }
        let resting = panel.frame
        mode.isPointedAt = true
        check(pump(timeout: 2) { panel.frame.width >= resting.width + 16 } && panel.frame.minX == resting.minX,
              "pointed at, it widens for ×, beside the light: \(panel.frame)")
        picture("1-pointed-at", in: directory)
        mode.isPointedAt = false
        check(pump(timeout: 2) { panel.frame == resting }, "and goes back: \(panel.frame)")
    }

    @available(macOS 26.0, *)
    private static func testFailing(_ mode: VoiceModeController, in directory: URL) {
        mode.standIn = { id, _, ends in
            StandInDictation(id: id, hears: { _ in }, ends: { _ in ends(.failure(VoiceError.unsupportedSystem)) })
        }
        mode.press()
        let stopped = StandInDictation.stopped
        mode.press()
        check(StandInDictation.stopped == stopped && pump(timeout: 2) { StandInDictation.stopped == stopped + 1 },
              "the click that stops leaves a moment for the last syllable")
        let failed = pump(timeout: 3) { if case .failed = mode.mode.phase { true } else { false } }
        check(failed, "a failure is said (\(mode.mode.phase))")
        _ = pump(timeout: 0.6) { false }
        picture("0-failed", in: directory)
        check(pump(timeout: 15) { mode.mode.phase == .ready }, "and goes away by itself")
        mode.standIn = nil
    }

    @available(macOS 26.0, *)
    private static func useRecording(_ mode: VoiceModeController, in directory: URL) {
        let recording = directory.appendingPathComponent("voice-mode.wav")
        if SpeechHelper.runsHere, SpeechModel().isInstalled, FileManager.default.fileExists(atPath: recording.path) {
            print("  the speech model hears \(recording.path)")
            mode.clip = (recording, speed: 1)
        } else {
            print("  a stand-in for the recognizer (no speech model here, or no \(recording.path))")
            mode.standIn = { StandInDictation(id: $0, hears: $1, ends: $2) }
        }
    }

    private static func testPlacing(_ mode: VoiceModeController, _ client: FakeTextClient, in directory: URL) {
        let before = client.inserted.count
        record(mode, "2-hearing", in: directory)
        let stopped = Date()
        mode.press()
        check(pump(timeout: 25) { mode.mode.phase == .placed }, String(format: "placed %.2f s after the click that stops", Date().timeIntervalSince(stopped)))
        check(client.inserted.count == before + 1 && client.inserted.last?.isEmpty == false, "it went into the field once: \(client.inserted.last ?? "-")")
        picture("3-placed", in: directory)
    }

    private static func testPassword(_ mode: VoiceModeController, _ controller: AllInOneIMEInputController, _ client: FakeTextClient, in directory: URL) {
        let before = client.inserted.count
        record(mode, nil, in: directory)
        mode.press()
        controller.passwordField = { true }
        check(pump(timeout: 25) { mode.mode.phase == .kept || mode.mode.phase == .placed } && mode.mode.phase == .kept,
              "a password field macOS hasn't told of yet: it is kept (\(mode.mode.phase))")
        mode.putKept()
        check(client.inserted.count == before, "and nothing goes into it, by itself or with Put in Field")
        controller.passwordField = { false }
        mode.discard()
        record(mode, nil, in: directory)
        mode.press()
        let probe = SecureInput.probe
        SecureInput.probe = { { -1 } }
        check(pump(timeout: 25) { mode.mode.phase == .kept }, "secure input comes on while it is on its way: it is kept (\(mode.mode.phase))")
        mode.putKept()
        check(client.inserted.count == before, "and nothing goes in while it is on")
        SecureInput.probe = probe
        mode.discard()
        record(mode, nil, in: directory)
        mode.press()
        mode.touched = { _ in true }
        check(pump(timeout: 25) { mode.mode.phase == .kept } && client.inserted.count == before, "a click or a key after the stop: it is kept too")
        mode.touched = { _ in false }
        mode.discard()
        record(mode, nil, in: directory)
        mode.press()
        mode.clicksElsewhere.clicked()
        check(pump(timeout: 25) { mode.mode.phase == .kept } && client.inserted.count == before, "a click elsewhere that macOS doesn't count yet: it is kept too")
        mode.discard()
    }

    private static func testKeeping(_ mode: VoiceModeController, _ controller: AllInOneIMEInputController, _ client: FakeTextClient, in directory: URL) {
        let before = client.inserted.count
        record(mode, nil, in: directory)
        mode.press()
        controller.activateServer(client)
        check(pump(timeout: 25) { mode.mode.phase == .kept }, "another field before the text is ready: it is kept (\(mode.mode.phase))")
        check(client.inserted.count == before && !mode.mode.text.isEmpty, "and nothing is typed: \(mode.mode.text)")
        _ = pump(timeout: 0.6) { false }
        picture("4-kept", in: directory)
        mode.putKept()
        check(pump(timeout: 2) { mode.mode.phase == .placed } && client.inserted.count == before + 1, "Put in Field puts it there")
        controller.deactivateServer(client)
        record(mode, nil, in: directory)
        mode.press()
        check(pump(timeout: 25) { mode.mode.phase == .kept } && client.inserted.count == before + 1, "without a field it is kept too")
        mode.discard()
        check(mode.mode.phase == .ready && mode.mode.text.isEmpty, "× forgets it")
    }

    private static func testLosing(_ mode: VoiceModeController, _ controller: AllInOneIMEInputController, _ client: FakeTextClient, in directory: URL) {
        let (losing, override) = (LosingClient(), controller.clientOverride)
        losing.bundleIDOverride = client.bundleIDOverride
        controller.clientOverride = losing
        controller.activateServer(losing)
        defer {
            controller.deactivateServer(losing)
            controller.clientOverride = override
        }
        for (readable, why) in [(true, "a field that takes nothing"), (false, "a field that can't be read back")] {
            losing.knowsRanges = readable
            record(mode, nil, in: directory)
            mode.press()
            _ = pump(timeout: 25) { !mode.mode.isRecording }
            _ = pump(timeout: 1.5) { false }
            check(mode.mode.phase != .placed && !mode.mode.text.isEmpty, "\(why): it isn't said to be in, and the text stays (\(mode.mode.phase))")
            mode.discard()
        }
    }

    private static func readPage(field: PageField?, holds: Bool?) {
        PageReaders.shared.field = { _, _ in field }
        PageReaders.shared.tellsNoField = { _ in false }
        PageReaders.shared.holds = { _, _ in holds }
        PageReaders.shared.keepAwake = { _, _ in }
    }

    private struct PageCase {
        let why: String
        let field: PageField
        var shown = false
        var puts: Int { field == .text ? 1 : 0 }
    }

    private static func testPage(_ mode: VoiceModeController, _ controller: AllInOneIMEInputController, _ client: FakeTextClient, in directory: URL) {
        controller.activateServer(client)
        defer { readPage(field: nil, holds: nil) }
        let cases = [
            PageCase(why: "the page shows it", field: .text, shown: true),
            PageCase(why: "the browser tells it's in, the page doesn't show it", field: .text),
            PageCase(why: "the page has no field with the caret", field: .untold),
            PageCase(why: "a password field in the page", field: .password),
        ]
        for page in cases {
            let (why, placed, puts) = (page.why, page.shown, page.puts)
            readPage(field: page.field, holds: page.shown)
            let before = client.inserted.count
            record(mode, nil, in: directory)
            mode.press()
            _ = pump(timeout: 25) { !mode.mode.isRecording }
            _ = pump(timeout: 1.5) { false }
            check(!mode.mode.copyable.isEmpty, "whatever it says, the text can be copied")
            check((mode.mode.phase == .placed) == placed && !mode.mode.text.isEmpty && client.inserted.count == before + puts,
                  "\(why): \(placed ? "said to be in" : "not said to be in") (\(mode.mode.phase), put \(client.inserted.count - before) times)")
            if puts == 0 {
                mode.putKept()
                check(pump(timeout: 2) { !mode.isPlacing } && client.inserted.count == before, "\(why): Put in Field puts nothing either")
            }
            mode.discard()
        }
    }

    private static func testPageStaysAwake(_ mode: VoiceModeController, in directory: URL) {
        let page = PageWatch()
        defer { readPage(field: nil, holds: nil) }
        func readPageAwake(field: PageField) {
            readPage(field: field, holds: true)
            PageReaders.shared.keepAwake = { await page.keepAwake(while: $1) }
            PageReaders.shared.holds = { _, _ in
                page.read()
                return true
            }
        }
        readPageAwake(field: .text)
        mode.press()
        check(pump(timeout: 1) { page.isAwake }, "the page is woken when the recording starts, not when it stops")
        check(pump(timeout: 20) { !mode.mode.text.isEmpty }, "words appear while the page is awake")
        mode.press()
        check(pump(timeout: 25) { mode.mode.phase == .placed } && page.readsAsleep == 0, "it is awake until the text is seen in it")
        check(pump(timeout: 2) { !page.isAwake }, "and is let go then")
        readPageAwake(field: .untold)
        record(mode, nil, in: directory)
        mode.press()
        check(pump(timeout: 25) { mode.mode.phase == .kept } && pump(timeout: 2) { !page.isAwake }, "kept: the page is let go")
        mode.isPointedAt = true
        check(pump(timeout: 1) { page.isAwake }, "pointing at the kept text wakes the page before the click")
        mode.isPointedAt = false
        check(pump(timeout: 1) { !page.isAwake }, "and pointing away lets it go")
        readPageAwake(field: .text)
        mode.putKept()
        check(pump(timeout: 3) { mode.mode.phase == .placed } && page.readsAsleep == 0, "Put in Field keeps it awake until the text is seen too")
        mode.discard()
    }

    private static func testNoField(_ mode: VoiceModeController, _ client: FakeTextClient, in directory: URL) {
        let asked = PageWatch(), before = client.inserted.count
        defer { readPage(field: nil, holds: nil) }
        PageReaders.shared.tellsNoField = { _ in true }
        record(mode, nil, in: directory)
        mode.press()
        check(pump(timeout: 25) { !mode.mode.isRecording } && mode.mode.phase == .kept && client.inserted.count == before,
              "an app whose focus is no text field: nothing is put in, the text is kept (\(mode.mode.phase))")
        mode.putKept()
        check(pump(timeout: 2) { !mode.isPlacing } && client.inserted.count == before, "nor with Put in Field")
        mode.discard()
        PageReaders.shared.tellsNoField = { _ in false }
        PageReaders.shared.field = { _, patience in
            asked.patience = patience
            return .untold
        }
        record(mode, nil, in: directory)
        _ = pump(timeout: 2.5) { false }
        mode.press()
        check(pump(timeout: 25) { mode.mode.phase == .kept } && (1.5...2.5).contains(asked.patience),
              "a page awake since the recording started isn't waited for long (\(asked.patience) s)")
        _ = pump(timeout: 0.5) { false }
        mode.putKept()
        check(pump(timeout: 2) { !mode.isPlacing } && asked.patience > 4, "one just woken is (\(asked.patience) s)")
        mode.discard()
    }

    @available(macOS 26.0, *)
    private static func testPageIsLetGo(_ mode: VoiceModeController, _ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        let page = PageWatch(), standIn = mode.standIn, clip = mode.clip
        PageReaders.shared.keepAwake = { await page.keepAwake(while: $1) }
        defer {
            (mode.standIn, mode.clip) = (standIn, clip)
            readPage(field: nil, holds: nil)
        }
        let ends: [(why: String, end: () -> Void)] = [
            ("discarded", { mode.discard() }),
            ("the field left while talking", { controller.deactivateServer(client) }),
            ("the bar closed", { mode.setOpen(false) }),
        ]
        for (why, end) in ends {
            mode.press()
            let woken = pump(timeout: 1) { page.isAwake }
            end()
            check(woken && pump(timeout: 2) { !page.isAwake }, "\(why): the page is let go")
            mode.discard()
            mode.setOpen(true)
            controller.activateServer(client)
        }
        mode.clip = nil
        mode.standIn = { id, _, ends in
            StandInDictation(id: id, hears: { _ in }, ends: { _ in ends(.failure(VoiceError.unsupportedSystem)) })
        }
        mode.press()
        let woken = pump(timeout: 1) { page.isAwake }
        mode.press()
        check(woken && pump(timeout: 3) { !page.isAwake }, "a failure: the page is let go")
        check(pump(timeout: 15) { mode.mode.phase == .ready }, "and the failure goes away")
    }

    private static func record(_ mode: VoiceModeController, _ name: String?, in directory: URL) {
        mode.press()
        check(mode.mode.phase == .listening, "a click starts listening (\(mode.mode.phase))")
        check(pump(timeout: 20) { !mode.mode.text.isEmpty }, "words appear while talking: \(mode.mode.text)")
        _ = pump(timeout: 1) { false }
        if let name { picture(name, in: directory) }
    }

    private static func tryVoiceMode(_ on: Bool) {
        let told = DistributedNotificationCenter.default().addObserver(
            forName: ExtensionSourceController.changedNotification, object: nil, queue: .main) { _ in
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        }
        defer { DistributedNotificationCenter.default().removeObserver(told) }
        let model = SettingsModel(configURL: Config.defaultURL)
        model.setTrial(.voiceModel, on: on)
        model.setTrial(.voiceMode, on: on)
        check(pump(timeout: 3) { (VoiceModeController.shared.panel != nil) == on }, "switched \(on ? "on" : "off") in Settings, the input method follows at once")
        _ = pump(timeout: 0.6) { false }
    }

    private static func hasVoiceModeItem(_ controller: AllInOneIMEInputController) -> Bool {
        controller.menu()?.items.contains { $0.action == #selector(AllInOneIMEInputController.toggleVoiceMode(_:)) } == true
    }

    private static func picture(_ name: String, in directory: URL) {
        guard let panel = VoiceModeController.shared.panel, let view = panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return check(false, "a picture of the bar") }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = directory.appendingPathComponent("voice-mode-\(name).png")
        check((try? rep.representation(using: .png, properties: [:])?.write(to: url)) != nil, "\(name): \(Int(panel.frame.width))×\(Int(panel.frame.height)) at \(panel.frame.origin)")
    }
}
