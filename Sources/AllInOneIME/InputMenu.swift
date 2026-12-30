import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import InputMethodKit

enum SettingsSpot: String, CaseIterable {
    case inputLanguages, pinyinScheme, chineseCharacters, fuzzyPinyin, personalDictionaries, removedCandidates, textReplacements
    case englishWords, codingLanguage
    case switchKey, translateAsYouType, candidateLayout, keyHints
    case autocomplete, suggestions, suggestionsInsert, appInserts, clipboardHistory, voiceInput
    case magicKey, actionKey, menuBarIcon, interfaceLanguage, iCloudSync
    case provider, model, apiKey, awsProfile, baseURL, testConnection, mcpServers
    case aiCommands, improveTranslates, jargonList, outputLanguages, questionContinueIn, rememberQuestions
    case hideSensitive, wordsToHide, appsWithoutAI, pageContext, learnEnglishWords, learned, installID
    case customCommands, agent, notes, plugins, scriptExtensions, extensionSources
    case typeOut, useSelection, previousAppSettings, configFile, rimeFolder
    case updates, troubleshoot, reportIssue
}

extension AllInOneIMEInputController {
    static let inputsTag = 0x494E_5054

    @MainActor
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let config = LiveConfig.currentIfValid
        UIText.choice = services.loadSettings().uiLanguage
        let settings = NSMenuItem(title: tr("设置…", "Settings…"), action: #selector(showPreferences(_:)), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let model = config.map { tr("模型：", "Model: ") + ($0.settings(for: $0.provider).model ?? "") } ?? tr("配置文件有误", "The config file has an error")
        let info = NSMenuItem(title: model, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)

        menu.addItem(.separator())
        let current = config ?? .default
        let named = { (language: OutputLanguage) in UIText.name(language, typing: current.typedChinese) }
        let outputItem = NSMenuItem(title: tr("翻译成：", "Translate to: ") + current.outputLanguages.map(named).joined(separator: tr("、", ", ")),
                                    action: nil, keyEquivalent: "")
        let outputs = NSMenu()
        for language in current.outputLanguages {
            let item = NSMenuItem(title: named(language), action: #selector(setOutputLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = language.code
            item.state = .on
            item.isEnabled = config != nil
            outputs.addItem(item)
        }
        outputs.addItem(.separator())
        let addOutput = NSMenuItem(title: tr("添加 / 排序语言…", "Add or Reorder Languages…"), action: #selector(showPreferences(_:)), keyEquivalent: "")
        addOutput.target = self
        addOutput.representedObject = SettingsSpot.outputLanguages.rawValue
        outputs.addItem(addOutput)
        outputItem.submenu = outputs
        menu.addItem(outputItem)

        let coding = current.codingLanguage.map(AppProfileText.codingTitle)
        let inputNames = current.inputs.map {
            SessionText.inputName($0, language: UIText.language, coding: coding, chinese: current.typedChinese)
        }
        let inputItem = NSMenuItem(title: tr("输入：", "Input: ") + inputNames.joined(separator: " + "),
                                   action: nil, keyEquivalent: "")
        let inputs = NSMenu()
        for language in current.inputLanguages {
            inputs.addItem(inputChoice(language, current: current, canChange: config != nil))
        }
        inputs.addItem(.separator())
        if current.inputs.count > 1 {
            let switchNote = NSMenuItem(title: current.switchKey == .capsLock
                                            ? tr("✓ 是默认；大写锁定键切换", "✓ is the default; Caps Lock switches")
                                            : tr("✓ 是默认；Shift 切换", "✓ is the default; Shift switches"),
                                        action: nil, keyEquivalent: "")
            switchNote.isEnabled = false
            inputs.addItem(switchNote)
        }
        let addInput = NSMenuItem(title: tr("添加语言…", "Add Languages…"), action: #selector(showPreferences(_:)), keyEquivalent: "")
        addInput.target = self
        addInput.representedObject = SettingsSpot.inputLanguages.rawValue
        inputs.addItem(addInput)
        inputItem.submenu = inputs
        inputItem.tag = Self.inputsTag
        menu.addItem(inputItem)
        if let appItem = appMenuItem(config: config, app: activeApp ?? appID) { menu.addItem(appItem) }
        menu.addItem(.separator())
        let rimeDir = NSMenuItem(title: tr("打开 Rime 用户目录", "Open Rime User Folder"), action: #selector(openRimeDirectory(_:)),
                                 keyEquivalent: "")
        rimeDir.target = self
        menu.addItem(rimeDir)
        let deploy = NSMenuItem(title: tr("重新部署词库", "Redeploy Dictionaries"), action: #selector(redeploy(_:)), keyEquivalent: "")
        deploy.target = self
        menu.addItem(deploy)
        menu.addItem(.separator())
        let report = NSMenuItem(title: tr("报告问题…", "Report an Issue…"), action: #selector(reportIssue(_:)), keyEquivalent: "")
        report.target = self
        menu.addItem(report)
        let newer = UpdateController.shared.available?.version
        let update = NSMenuItem(title: newer.map { tr("更新到 \($0)…", "Update to \($0)…") } ?? tr("检查更新…", "Check for Updates…"),
                                action: #selector(checkForUpdates(_:)), keyEquivalent: "")
        update.target = self
        menu.addItem(update)
        return menu
    }

    @MainActor
    private func inputChoice(_ language: Language, current: Config, canChange: Bool) -> NSMenuItem {
        let isInstalled = LanguagePackManager.shared.isUsable(language)
        let isOff = LanguagePackManager.isOff(language)
        var title = SessionText.inputName(language, language: UIText.language, chinese: current.typedChinese)
        if !isInstalled {
            title += tr("（还没有语言包）", " (no language pack yet)")
        } else if isOff {
            title += tr("（暂时停用）", " (off for now)")
        }
        let item = NSMenuItem(title: title, action: #selector(setDefaultInput(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = language.rawValue
        item.state = current.defaultInput == language ? .on : .off
        item.isEnabled = canChange && isInstalled && !isOff
        return item
    }

    static func menuItem(from sender: Any?) -> NSMenuItem? {
        if let item = sender as? NSMenuItem { return item }
        guard let info = sender as? NSDictionary else { return nil }
        return info[kIMKCommandMenuItemName as Any] as? NSMenuItem
    }

    @objc func setOutputLanguage(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard let raw = Self.menuItem(from: sender)?.representedObject as? String else {
                log.error("output menu action without a language")
                return
            }
            do {
                try Config.change { config in
                    config.outputLanguage = OutputLanguage(raw)
                    config.normalizeLanguages()
                }
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                log.notice("output language now \(raw, privacy: .public)")
            } catch {
                log.error("could not update the output language: \(String(describing: error), privacy: .public)")
            }
        }
    }

    static let autocompleteDestinationTag = 0x4143_4C4E

    @MainActor
    func addingAutocomplete(to menu: NSMenu) -> NSMenu {
        let config = LiveConfig.currentIfValid
        let shown = AutocompleteSwitch.shown(config ?? .default)
        var items: [NSMenuItem] = []
        let model = Provider.hosted.displayName
        let autocomplete = NSMenuItem(title: tr("续写（Beta） · \(model)", "Autocomplete (Beta) · \(model)"), action: #selector(toggleAutocomplete(_:)), keyEquivalent: "")
        autocomplete.target = self
        autocomplete.state = shown.on ? .on : .off
        autocomplete.isEnabled = config != nil && shown.available
        autocomplete.toolTip = AutocompleteSwitch.store.metrics.summary(language: UIText.language)
            ?? tr("停一下，光标后出现浅紫色的字，按 Tab 接受", "Pause, and the rest of the sentence shows in violet after the caret; Tab takes it")
        items.append(autocomplete)
        for line in AutocompleteSwitch.lineItems(shown, config ?? .default) {
            if line.action == nil { line.tag = Self.autocompleteDestinationTag } else { line.target = self }
            items.append(line)
        }
        let after = menu.items.firstIndex { $0.tag == Self.inputsTag }.map { $0 + 1 } ?? menu.items.count
        for (offset, item) in items.enumerated() { menu.insertItem(item, at: after + offset) }
        return menu
    }

    @objc func toggleAutocomplete(_ sender: Any?) {
        MainActor.assumeIsolated { _ = AutocompleteSwitch.set(!AutocompleteSwitch.shown(LiveConfig.current).on, notify: self) }
    }

    @objc func signInForAutocomplete(_ sender: Any?) {
        MainActor.assumeIsolated { _ = AutocompleteSwitch.set(true, notify: self) }
    }

    @objc func setDefaultInput(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard let raw = Self.menuItem(from: sender)?.representedObject as? String, let language = Language(rawValue: raw) else {
                log.error("input menu action without a language")
                return
            }
            do {
                let config = try Config.change { config in
                    config.defaultInput = language
                    config.normalizeLanguages()
                }
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                log.notice("default input now \(config.defaultInput.rawValue, privacy: .public)")
                applySettings()
            } catch {
                log.error("could not update the default input: \(String(describing: error), privacy: .public)")
            }
        }
    }

    @MainActor
    func addingCode(to menu: NSMenu) -> NSMenu {
        let config = LiveConfig.currentIfValid
        let current = config ?? .default
        guard let coding = current.codingLanguage,
              let inputs = menu.items.lazy.compactMap(\.submenu).first(where: { $0.items.contains { $0.action == #selector(setDefaultInput(_:)) } }),
              let last = inputs.items.lastIndex(where: { $0.action == #selector(setDefaultInput(_:)) }) else { return menu }
        let code = NSMenuItem(title: AppProfileText.inputName(.code, current), action: nil, keyEquivalent: "")
        code.image = NSImage(systemSymbolName: "curlybraces", accessibilityDescription: nil)
        let languages = NSMenu()
        let packs = CodingPackManager.shared
        for offered in CodingLanguagePack.choices(current, installed: packs.installed) {
            let installed = packs.installed.contains { $0.language == offered.language }
            let item = NSMenuItem(title: offered.title + (installed ? "" : tr("（下载语言包）", " (downloads a language pack)")),
                                  action: #selector(setCodingLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = offered.language
            item.state = offered.language == coding ? .on : .off
            item.isEnabled = config != nil && !packs.isDownloading(offered.language)
            languages.addItem(item)
        }
        code.submenu = languages
        inputs.insertItem(code, at: last + 2)
        inputs.insertItem(.separator(), at: last + 3)
        return menu
    }

    @objc func setCodingLanguage(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard let language = Self.menuItem(from: sender)?.representedObject as? String else {
                log.error("input menu action without a coding language")
                return
            }
            let packs = CodingPackManager.shared
            if !packs.installed.contains(where: { $0.language == language }) {
                let title = AppProfileText.codingTitle(language)
                showNotice(tr("正在下载 \(title) 编程语言包，好了就切到代码（\(title)）", "Downloading the \(title) coding pack: Code is in \(title) once it's in"),
                           client: nil)
            }
            packs.pick(language) { language in
                do {
                    try Config.change { $0.codingLanguage = language }
                    NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                    log.notice("Code's language now \(language, privacy: .public)")
                    AllInOneIMEInputController.activeController?.applySettings()
                } catch {
                    log.error("could not change Code's language: \(String(describing: error), privacy: .public)")
                }
            }
        }
    }

    static func toggled(_ language: Language, in languages: [Language]) -> [Language] { SessionText.toggled(language, in: languages) }

    override func showPreferences(_ sender: Any!) {
        MainActor.assumeIsolated {
            perform(composer.commitAll(), client: nil)
            if let spot = (Self.menuItem(from: sender)?.representedObject as? String).flatMap(SettingsSpot.init(rawValue:)) {
                SettingsWindow.shared.show(page: spot.page, spot: spot, activating: true)
            } else {
                SettingsWindow.shared.show(activating: true)
            }
        }
    }

    @objc func checkForUpdates(_ sender: Any?) {
        MainActor.assumeIsolated {
            perform(composer.commitAll(), client: nil)
            SettingsWindow.shared.show(page: SettingsSpot.updates.page, spot: .updates, activating: true)
            if UpdateController.shared.available == nil { UpdateController.shared.check(userInitiated: true) }
        }
    }

    @objc func reportIssue(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard Self.activeController === self, let target = clientOverride ?? client() else {
                log.notice("Report an Issue…: no text field being typed in, Settings' sheet")
                let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                SettingsWindow.shared.show(page: SettingsSpot.reportIssue.page, spot: .reportIssue, activating: true)
                return SettingsReportDraft.shared.start(config: services.loadSettings(), frontApp: front)
            }
            perform(composer.commitAll(), client: target)
            perform(composer.reportIssue(), client: target)
        }
    }

    @objc func openRimeDirectory(_ sender: Any?) {
        MainActor.assumeIsolated {
            if let dir = RimeService.shared.userDataDir { NSWorkspace.shared.openWithoutWaiting(dir) }
        }
    }

    @objc func redeploy(_ sender: Any?) {
        MainActor.assumeIsolated {
            perform(composer.commitAll(), client: nil)
            session.dropEngine()
            RimeService.shared.redeploy()
        }
    }
}
