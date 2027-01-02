import AllInOneIMECore
import AppKit
import InputMethodKit

@MainActor
enum TranslateModeShared {
    static let noticeLasting: TimeInterval = 1.5
    static var state = TranslateMode.State()
    static var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    static var shiftHeld: () -> Bool = { NSEvent.modifierFlags.contains(.shift) && NSEvent.pressedMouseButtons == 0 }
    static var shiftDown: () -> Bool = { NSEvent.modifierFlags.contains(.shift) }
    static var stickyKeys: () -> Bool = { universalAccess?.bool(forKey: "stickyKey") ?? false }
    private static let universalAccess = UserDefaults(suiteName: "com.apple.universalaccess")
    static var toldSecureInput = false
    static var defaults = UserDefaults.standard
    static let lastTargetKey = "translateModeTarget"
    static var lastTarget: OutputLanguage? {
        get { defaults.string(forKey: lastTargetKey).map(OutputLanguage.init) }
        set { defaults.set(newValue?.code, forKey: lastTargetKey) }
    }
    static var listOpen = false
    static var chipToken = 0

    static func watchApps() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  isOtherApp(pid: app.processIdentifier, id: app.bundleIdentifier,
                             frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier) else { return }
            let id = app.bundleIdentifier
            MainActor.assumeIsolated { AllInOneIMEInputController.otherAppActivated(id) }
        }
    }

    nonisolated static func isOtherApp(pid: pid_t, id: String?, frontmost: pid_t?) -> Bool {
        pid != ProcessInfo.processInfo.processIdentifier && id != Updater.settingsBundleID && frontmost == pid
    }
}

extension AllInOneIMEInputController {
    private var modeApp: String? { (clientOverride ?? client())?.bundleIdentifier() }

    @MainActor
    func translateModeKeyDown() {
        guard composer.translateMode != nil else { return }
        TranslateModeShared.listOpen = false
        scheduleChipRefresh()
        guard session.nothingLeavesDevice() else {
            TranslateModeShared.toldSecureInput = false
            return
        }
        guard !TranslateModeShared.toldSecureInput, !SecureInput.blocksComposing(clientOverride ?? client()) else { return }
        TranslateModeShared.toldSecureInput = true
        showNotice(tr("边打边译：系统安全输入开着，照原样上屏", "Translate as You Type: secure input is on, text goes in as typed"), client: nil)
    }

    @MainActor
    func toggleTranslateMode() {
        if TranslateModeShared.state.isOn { leaveTranslateMode() } else { enterTranslateMode() }
    }

    @MainActor
    func setTranslateMode(_ on: Bool) {
        guard on != TranslateModeShared.state.isOn else { return }
        toggleTranslateMode()
    }

    @MainActor
    private func enterTranslateMode() {
        let config = services.loadSettings()
        guard let session = TranslateModeShared.state.enter(last: TranslateModeShared.lastTarget, config: config) else {
            showNotice(noTargetText, client: nil)
            return
        }
        log.notice("Translate as You Type on (into \(session.target.code, privacy: .public))")
        let app = modeApp
        let allowed = config.allowsAI(in: app)
        perform(composer.setTranslateMode(allowed ? session : nil), client: nil)
        MenuBarIcon.shared.setTranslating(true)
        NewFeatures.shared.settle(.translateAsYouType)
        showOnNotice(session, allowed: allowed)
    }

    @MainActor
    private func leaveTranslateMode() {
        log.notice("Translate as You Type off")
        TranslateModeShared.state.leave()
        TranslateModeShared.listOpen = false
        perform(composer.setTranslateMode(nil), client: nil)
        MenuBarIcon.shared.setTranslating(false)
        showNotice(tr("边打边译 已关闭", "Translate as You Type off"), client: nil, lasting: TranslateModeShared.noticeLasting)
    }

    @MainActor
    func translateModeActivated(app: String?) {
        TranslateModeShared.listOpen = false
        let config = services.loadSettings()
        let transition = TranslateModeShared.state.activated(app: app, last: TranslateModeShared.lastTarget, config: config)
        let allowed = config.allowsAI(in: app)
        perform(composer.setTranslateMode(TranslateModeShared.state.session.flatMap { allowed ? $0 : nil }), client: nil)
        MenuBarIcon.shared.setTranslating(TranslateModeShared.state.isOn)
        switch transition {
        case let .entered(session):
            log.notice("Translate as You Type on (the app translates always)")
            showOnNotice(session, allowed: allowed)
        case .left:
            log.notice("Translate as You Type off (another app)")
        case .unchanged:
            break
        }
        refreshTranslateChip()
    }

    @MainActor
    static func otherAppActivated(_ app: String?) {
        let field = activeController
        if let field { field.apply(field.session.otherAppActivated(), client: nil) }
        let config = field?.services.loadSettings() ?? LiveConfig.current
        guard case .left = TranslateModeShared.state.appActivated(app, config: config) else { return }
        log.notice("Translate as You Type off (another app)")
        TranslateModeShared.listOpen = false
        MenuBarIcon.shared.setTranslating(false)
        guard let field else { return }
        field.perform(field.composer.setTranslateMode(nil), client: nil)
        field.refreshTranslateChip()
    }

    @MainActor
    func translateModeFollow(_ config: Config) {
        if TranslateModeShared.state.isOn, !config.translateAsYouType { return leaveTranslateMode() }
        guard TranslateModeShared.state.follow(outputs: config.outputLanguages, inputs: config.inputLanguages,
                                               chinese: config.typedChinese) else { return }
        let session = TranslateModeShared.state.session
        let now = session.map { "into " + $0.target.code } ?? "off"
        log.notice("Translate as You Type: \(now, privacy: .public) (the target was removed, or is what Chinese is typed in now)")
        if session == nil { TranslateModeShared.listOpen = false }
        perform(composer.setTranslateMode(session.flatMap { config.allowsAI(in: modeApp) ? $0 : nil }), client: nil)
        MenuBarIcon.shared.setTranslating(TranslateModeShared.state.isOn)
        refreshTranslateChip()
        if session == nil { showNotice(noTargetText, client: nil) }
    }

    @MainActor
    private func showOnNotice(_ session: TranslateMode.Session, allowed: Bool) {
        let typed = composer.inputLanguage, chinese = composer.chineseCharacters
        let from = typed.matches(session.target, chinese: chinese)
            ? composer.inputLanguages.first { !$0.matches(session.target, chinese: chinese) } : typed
        let languages = (from.map { UIText.name(OutputLanguage($0, chinese: chinese)) + " → " } ?? "")
            + UIText.name(session.target, typing: chinese)
        let why = !allowed ? tr(" · 这个 App 里关了 AI，照原样上屏", " · AI is off in this app, text goes in as typed")
            : self.session.nothingLeavesDevice() ? tr(" · 系统安全输入开着，暂时照原样上屏", " · secure input is on, text goes in as typed for now") : ""
        let text = tr("边打边译 已开启：\(languages) · 再长按 Shift 关闭", "Translate as You Type on: \(languages) · hold Shift again to turn off")
        showNotice(text + why, client: nil, lasting: why.isEmpty ? TranslateModeShared.noticeLasting : nil)
    }

    @MainActor
    func translateModeHoldHint() -> String {
        if TranslateModeShared.state.isOn {
            return tr("继续按住 → 关闭边打边译", "Keep holding → Translate as You Type off")
        }
        let config = services.loadSettings()
        guard config.hasLanguageToTranslateInto,
              TranslateMode.target(last: TranslateModeShared.lastTarget, outputs: config.outputLanguages) != nil else {
            return noTargetText
        }
        return tr("继续按住 → 边打边译", "Keep holding → Translate as You Type")
    }

    private var noTargetText: String {
        let page = SettingsSpot.outputLanguages.page.title
        return tr("没有要翻译成的语言：在设置 →「\(page)」里加一种", "No language to translate into: add one in Settings → \(page)")
    }

    @MainActor
    func translateChip() -> TranslateMode.Chip? {
        guard composer.translateMode != nil, Self.activeController === self,
              !SecureInput.blocksComposing(clientOverride ?? client()) else { return nil }
        return composer.translateModeChip(choices: TranslateModeShared.listOpen ? services.loadSettings().outputLanguages : nil)
    }

    @MainActor
    var translateChipListShown: Bool { TranslateModeShared.listOpen && translateChip() != nil }

    @MainActor
    func showTranslateChip(_ client: IMKTextInput?) -> Bool {
        guard let client, let chip = translateChip() else { return false }
        let model = PanelPresenter.chipModel(chip, notice: notice, language: UIText.language)
        let panel = CandidatePanel.shared
        panel.take(by: self, CandidatePanel.Handlers(
            select: { [weak self] index in
                guard model.rows.indices.contains(index), let choice = model.rows[index].choice else { return }
                self?.pickTranslateTarget(choice)
            },
            delete: nil,
            scroll: { [weak self] steps in self?.received(.scroll(steps)) },
            chip: { [weak self] part in self?.translateChipClicked(part) },
            handoff: nil, caret: nil))
        show(model, anchoredIn: client, keepingUnchanged: true)
        return true
    }

    @MainActor
    func translateChipClicked(_ part: CandidateView.ChipPart) {
        guard translateChip() != nil else { return }
        switch part {
        case .source:
            TranslateModeShared.listOpen = false
            perform(composer.shiftTapped(), client: nil)
        case .target:
            TranslateModeShared.listOpen.toggle()
        }
        refreshTranslateChip()
    }

    @MainActor
    func pickTranslateTarget(_ index: Int) {
        guard let language = translateChip()?.choice(at: index) else { return }
        TranslateModeShared.listOpen = false
        TranslateModeShared.lastTarget = language
        log.notice("Translate as You Type: into \(language.code, privacy: .public) (picked)")
        if let session = TranslateModeShared.state.retarget(language) {
            perform(composer.setTranslateMode(session), client: nil)
        }
        refreshTranslateChip()
    }

    @MainActor
    func refreshTranslateChip() {
        let panel = CandidatePanel.shared
        let shown = panel.isShowing && panel.owner === self && panel.view.model.chip != nil
        guard shown || translateChip() != nil else { return }
        showPanel(clientOverride ?? client())
    }

    @MainActor
    func scheduleChipRefresh() {
        TranslateModeShared.chipToken += 1
        let token = TranslateModeShared.chipToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, token == TranslateModeShared.chipToken, self.session.shownPanel() == nil else { return }
            self.refreshTranslateChip()
        }
    }

    @MainActor
    func hideTranslateChip() {
        TranslateModeShared.listOpen = false
        let panel = CandidatePanel.shared
        if panel.isShowing, panel.owner === self, panel.view.model.chip != nil { panel.hide() }
    }
}
