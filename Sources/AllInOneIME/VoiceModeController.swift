import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

@MainActor
final class VoiceModeController: ObservableObject {
    static let shared = VoiceModeController()
    static let closedKey = "voiceModeClosed"
    private static let lastSyllable = 0.2

    @Published private(set) var mode = VoiceMode() {
        didSet { if mode.phase != .finishing { clicksElsewhere.stop() } }
    }
    @Published var isPointedAt = false {
        didSet { if isPointedAt, mode.phase == .kept || mode.phase == .unsure { keepPageAwake() } }
    }
    @Published private(set) var isPlacing = false
    var clip: (url: URL, speed: Double)?
    var standIn: (@MainActor (_ id: Int, _ hears: @escaping ModelDictation.Text, _ ends: @escaping ModelDictation.Finish) -> AnyObject)?
    var touched: @MainActor (_ within: TimeInterval) -> Bool = { RecentInput.shared.used([.press, .key], within: $0) }
    let clicksElsewhere = ClickWatch()
    private var stoppedAt: TimeInterval = 0
    private var dictation: AnyObject?
    private static let wakingPatience: TimeInterval = 5
    private static let awakePatience: TimeInterval = 1.5
    private var awake: (app: String?, since: TimeInterval)?
    private var clock: Timer?
    private(set) var panel: VoiceModePanel?
    private var observer: NSObjectProtocol?
    private var awayObservers: [NSObjectProtocol] = []

    private var hearsMicrophone: Bool { clip == nil && standIn == nil }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var nothingHeard: String { tr("没有听到说话", "Didn't hear anything") }

    static func isOffered(_ config: Config = LiveConfig.current) -> Bool {
        guard Features.voiceInput, #available(macOS 26.0, *) else { return false }
        return config.tries(.voiceMode)
    }

    var isOpen: Bool { Self.isOffered() && !UserDefaults.standard.bool(forKey: Self.closedKey) }

    func start() {
        observer = NotificationCenter.default.addObserver(forName: .allInOneIMEConfigChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                _ = LiveConfig.current
                LiveConfig.whenRead { MainActor.assumeIsolated { VoiceModeController.shared.follow() } }
            }
        }
        follow()
    }

    func setOpen(_ open: Bool) {
        if open { UserDefaults.standard.removeObject(forKey: Self.closedKey) } else { UserDefaults.standard.set(true, forKey: Self.closedKey) }
        follow()
    }

    private func follow() {
        if !Self.isOffered(), UserDefaults.standard.bool(forKey: Self.closedKey) { UserDefaults.standard.removeObject(forKey: Self.closedKey) }
        guard isOpen else { return hide() }
        guard panel == nil else { return }
        if awayObservers.isEmpty {
            awayObservers = MacAway.observe(distributed: DistributedNotificationCenter.default()) { _ in
                let shared = VoiceModeController.shared
                shared.perform(shared.mode.away(now: shared.now))
            }
        }
        let panel = VoiceModePanel(controller: self)
        self.panel = panel
        panel.orderFrontRegardless()
    }

    private func hide() {
        guard let panel else { return }
        perform(mode.discard())
        (mode, isPointedAt, isPlacing) = (VoiceMode(), false, false)
        clock?.invalidate()
        clock = nil
        panel.orderOut(nil)
        self.panel = nil
    }

    func press() {
        isPlacing = false
        perform(mode.press(field: field?.name, now: now))
    }

    func copy() { perform(mode.copy()) }

    func discard() {
        isPlacing = false
        perform(mode.discard())
    }

    func putKept() {
        guard !isPlacing else { return }
        let id = mode.id
        isPlacing = true
        keepPageAwake()
        findField { [self] name in
            guard isPlacing, mode.id == id else { return }
            isPlacing = false
            guard name != nil else { return NSSound.beep() }
            perform(mode.putKept())
        }
    }

    private func perform(_ actions: [VoiceMode.Action]) {
        for action in actions {
            switch action {
            case let .start(id):
                keepPageAwake()
                listen(id)
            case let .stop(id):
                stoppedAt = now
                clicksElsewhere.start()
                keepPageAwake()
                stopAfterLastSyllable(id)
            case let .cancel(id): cancel(id)
            case let .put(text): put(text)
            case let .copy(text):
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        }
        runClock()
    }

    private var isResting: Bool { [.ready, .kept, .unsure].contains(mode.phase) }

    private func keepPageAwake() {
        let app = field?.client.bundleIdentifier()
        if awake?.app != app { awake = (app, now) }
        let keep = PageReaders.shared.keepAwake
        Task {
            await keep(app) { self.needsPage(of: app) }
            while needsPage(of: app) { try? await Task.sleep(for: .milliseconds(100)) }
            if awake?.app == app { awake = nil }
        }
    }

    private func needsPage(of app: String?) -> Bool {
        switch mode.phase {
        case .finishing: true
        case .listening: isIn(app)
        case .kept, .unsure: isPlacing || isPointedAt && isIn(app)
        case .ready, .placed, .failed: isPlacing
        }
    }

    private var patience: TimeInterval { max(Self.awakePatience, Self.wakingPatience - (now - (awake?.since ?? now))) }

    private func isIn(_ app: String?) -> Bool {
        AllInOneIMEInputController.activeController != nil && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == app
    }

    private func runClock() {
        guard clock == nil, !isResting else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { VoiceModeController.shared.tick() }
        }
    }

    private func tick() {
        perform(mode.tick(now: now, limit: LiveConfig.current.voiceLimit, nothingHeard: nothingHeard))
        guard isResting else { return }
        clock?.invalidate()
        clock = nil
    }
}

extension VoiceModeController {
    private struct Field {
        let controller: AllInOneIMEInputController
        let client: IMKTextInput
        var name: String { "\(ObjectIdentifier(controller).hashValue) \(controller.fieldSession)" }
    }

    private var field: Field? {
        guard let controller = AllInOneIMEInputController.activeController, !controller.composer.isComposing,
              let client: IMKTextInput = controller.clientOverride ?? controller.client(), !SecureInput.blocksComposing(client),
              client.bundleIdentifier() == NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return nil }
        return Field(controller: controller, client: client)
    }

    private func findField(_ found: @escaping @MainActor (_ name: String?) -> Void) {
        guard let asked = field else { return found(nil) }
        let name = asked.name
        askWhereTextGoes(asked) { [self] place in found(place == .text && field?.name == name ? name : nil) }
    }

    private func askWhereTextGoes(_ field: Field, _ told: @escaping @MainActor (PageField) -> Void) {
        let harness = field.controller.passwordField?()
        guard harness != true else { return told(.password) }
        let (isSecure, app, patience) = (AllInOneIMEInputController.focusedFieldReaders.isSecure, field.client.bundleIdentifier(), patience)
        let (page, tellsNoField) = (PageReaders.shared.field, PageReaders.shared.tellsNoField)
        DispatchQueue.global(qos: .userInitiated).async {
            let isPassword = harness ?? (isSecure(app) == true)
            let place = page(app, patience) ?? (isPassword ? .password : tellsNoField(app) ? .untold : .text)
            DispatchQueue.main.async { MainActor.assumeIsolated { told(place) } }
        }
    }

    private func put(_ text: String) {
        guard let field else { return }
        let arrival = TextArrival(text, in: field.client)
        guard field.controller.insertUnlessPassword(text, into: field.client) else { return }
        field.controller.received(.textPutInWithoutKey)
        mode.notSeen(now: now)
        let id = mode.id
        isPlacing = true
        Task { @MainActor in
            let arrived = await arrival.isSeen()
            guard isPlacing, mode.id == id else { return }
            isPlacing = false
            if arrived { mode.placed(now: now) }
            log.notice("voice mode: put in (\(text.count, privacy: .public) chars), seen in the field: \(arrived, privacy: .public)")
            runClock()
        }
    }

    @available(macOS 26.0, *)
    private func current(_ id: Int) -> (any Dictating)? {
        (dictation as? any Dictating).flatMap { $0.id == id ? $0 : nil }
    }

    private func stopAfterLastSyllable(_ id: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lastSyllable) { [self] in
            if #available(macOS 26.0, *), let session = current(id) { session.stop() }
        }
    }

    private func cancel(_ id: Int) {
        guard #available(macOS 26.0, *), let session = current(id) else { return }
        session.cancel()
        dictation = nil
    }

    private func listen(_ id: Int) {
        guard #available(macOS 26.0, *), !hearsMicrophone || VoiceInput.isSupported else {
            return mode.failed(UIText.describe(VoiceError.unsupportedSystem), id: id, now: now)
        }
        let config = LiveConfig.current
        let language = AllInOneIMEInputController.activeController?.composer.inputLanguage ?? config.defaultInput
        if hearsMicrophone, let obstacle = obstacle(language) { return mode.failed(obstacle, id: id, now: now) }
        let hears: ModelDictation.Text = { [weak self] in self?.hears($0, id: id) }
        let ends: ModelDictation.Finish = { [weak self] in self?.finished($0, id: id, language: language) }
        let session = (standIn?(id, hears, ends) as? any Dictating) ?? Dictation.session(
            id: id, language: language, settings: config, jargon: { LiveJargon.entries(for: $0) }, onText: hears, onFinish: ends)
        dictation = session
        session.start(source: clip.map { .file($0.url, speed: $0.speed) } ?? .microphone)
    }

    private func hears(_ text: String, id: Int) { mode.hears(text, id: id, now: now) }

    private func finished(_ result: Result<String, Error>, id: Int, language: Language) {
        guard id == mode.id else { return }
        dictation = nil
        switch result {
        case let .success(text):
            findField { [self] name in
                let stays = name != nil && !clicksElsewhere.hasClicked && !touched(now - stoppedAt)
                perform(mode.finished(text, id: id, field: stays ? name : nil, now: now, nothingHeard: nothingHeard))
            }
        case let .failure(VoiceError.modelMissing(missing)):
            VoiceInput.startDownload(missing, chinese: LiveConfig.current.typedChinese) { _ in }
            mode.failed(tr("正在下载语音模型，好了再点", "Downloading the speech model. Click again once it's ready"), id: id, now: now)
        case let .failure(error):
            log.error("voice mode failed: \(String(describing: error), privacy: .public)")
            mode.failed(UIText.describe(error), id: id, now: now)
        }
    }

    private func obstacle(_ language: Language) -> String? {
        switch VoiceInput.microphoneAccess {
        case .notDetermined:
            Task { _ = await VoiceInput.requestMicrophoneAccess() }
            return tr("请允许使用麦克风，然后再点一下", "Allow the microphone, then click again")
        case .denied:
            return tr("没有麦克风权限：系统设置 → 隐私与安全性 → 麦克风 → 打开 AllInOneIME",
                      "No microphone access: System Settings → Privacy & Security → Microphone → turn on AllInOneIME")
        case .granted:
            return VoiceInput.downloads[language] == nil ? nil
                : tr("正在下载语音模型，好了再点", "Downloading the speech model. Click again once it's ready")
        }
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func addingVoiceMode(to menu: NSMenu) -> NSMenu {
        guard VoiceModeController.isOffered() else { return menu }
        let item = NSMenuItem(title: tr("语音模式", "Voice Mode"), action: #selector(toggleVoiceMode(_:)), keyEquivalent: "")
        item.target = self
        item.state = VoiceModeController.shared.isOpen ? .on : .off
        menu.insertItem(item, at: min(1, menu.items.count))
        return menu
    }

    @objc func toggleVoiceMode(_ sender: Any?) {
        MainActor.assumeIsolated { VoiceModeController.shared.setOpen(!VoiceModeController.shared.isOpen) }
    }
}
