import AllInOneIMECore
import AllInOneIMERime
import AppKit
import SwiftUI

extension SettingsView {
    @ViewBuilder var generalSections: some View {
        InputSourceStepSection(status: .shared)
        appearanceSection
        ICloudSyncSection(model: model)
        Section {
            UpdateLinkRow(updates: .shared, model: model) { leave(to: .updates) }
            troubleshootRow
            SettingsLinkRow(title: SettingsPage.week.title, note: nil) { leave(to: .week) }
            SettingsLinkRow(title: SettingsPage.advanced.title, note: nil) { leave(to: .advanced) }
            SettingsLinkRow(title: SettingsPage.about.title, note: nil, value: Self.version) { leave(to: .about) }
        }
    }

    @ViewBuilder var advancedSections: some View {
        Section { actionKeyRow }.disabled(!model.canSave)
        typeOutSection
        typingSection
        PreviousAppSettingsSection(model: model)
        filesSection
    }

    private var troubleshootRow: some View {
        LabeledContent {
            HStack(spacing: 8) {
                ReportIssueButton(config: model.config)
                Button(tr("检查一下", "Check")) { troubleshooting = true }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HelpTitle(title: tr("哪里不对？", "Something wrong?"), help: Self.troubleshootHelp)
                TroubleshootSummary(assistant: assistant)
            }
        }
        .settingsRow(.troubleshoot, standingIn: [.reportIssue], shown: model.spot)
    }

    private static var troubleshootHelp: FeatureHelp {
        FeatureHelp(title: SettingsSpot.troubleshoot.title, line: SettingsSpot.troubleshoot.note ?? "",
                    note: tr("「报告问题」：AI 按版本号和按键、事件、设置的种类写一份草稿，不含你打的字。你看过以后，发给我们。",
                             "Report an Issue: the AI drafts a report from versions and kinds of keys, events and settings, never your text. You send it to us."))
    }

    var versionSection: some View {
        Section {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                Text("AllInOneIME").font(.title2).bold()
                if let version = Self.version {
                    Text(tr("版本 \(version)", "Version \(version)")).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Text("© 2026 MicroZ LLC · FSL-1.1-ALv2").font(.callout).foregroundStyle(.secondary)
                ChordText(commandsSummary, style: .callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            HStack(spacing: 18) {
                ForEach(Self.links, id: \.address) { link in
                    if let url = URL(string: link.address) { Link(link.title, destination: url) }
                }
                Spacer()
            }
        }
    }

    private static var links: [(title: String, address: String)] {
        [(tr("网站", "Website"), "https://allinoneime.com"),
         (tr("使用说明", "Documentation"), "https://allinoneime.com/docs"),
         (tr("更新日志", "Changelog"), "https://github.com/MicroZ-LLC/AllInOneIME/releases"),
         (tr("源代码", "Source code"), "https://github.com/MicroZ-LLC/AllInOneIME")]
    }

    @ViewBuilder var filesSection: some View {
        Section {
            let path = (model.configURL.path as NSString).abbreviatingWithTildeInPath
            LabeledContent {
                HStack(spacing: 8) {
                    Button(SettingsSpot.rimeFolder.title) { NSWorkspace.shared.openWithoutWaiting(RimeDirectories.user) }
                        .help(SettingsSpot.rimeFolder.note ?? "")
                    Button(tr("打开", "Open")) { NSWorkspace.shared.openWithoutWaiting(model.configURL) }
                }
            } label: {
                titled(SettingsSpot.configFile.title, path)
            }
            .settingsRow(.configFile, shown: model.spot)
            if let saveError = model.saveError {
                Text(saveError).foregroundStyle(.red)
            }
        } header: {
            SectionTitle(tr("文件", "Files"), icon: CommandIcons.advanced)
        } footer: {
            Text(tr("改完立即生效，不用重启。", "Changes apply right away, with no restart."))
                .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder var typingSection: some View {
        if !model.config.useSelection {
            Section {
                RestoreDefaultRow(title: SettingsSpot.useSelection.title + tr("：", ": ") + tr("关", "Off"),
                                  note: RestoreDefaultRow.defaultIs(tr("开", "On"))) {
                    model.config.useSelection = true
                }
                .settingsRow(.useSelection, shown: model.spot)
            }
            .disabled(!model.canSave)
        }
    }

    @ViewBuilder var appearanceSection: some View {
        Section {
            Toggle(isOn: Binding(get: { model.config.menuBarIcon }, set: { model.setMenuBarIcon($0) })) {
                titled(.menuBarIcon)
            }
            .settingsRow(.menuBarIcon, shown: model.spot)
            .disabled(!model.canSave)
            Picker(SettingsSpot.interfaceLanguage.title,
                   selection: Binding(get: { InterfaceLanguage.code(forSetting: model.config.uiLanguage, shipped: UIText.shipped) },
                                      set: { model.setUILanguage($0.map(InterfaceLanguage.setting(for:))) })) {
                Text(tr("跟随系统", "Follow the system")).tag(String?.none)
                Divider()
                ForEach(UIText.shipped, id: \.self) { code in
                    Text(InterfaceLanguage.name(code)).tag(String?.some(code))
                }
            }
            .pickerStyle(.menu)
            .settingsRow(.interfaceLanguage, shown: model.spot)
        }
    }

    @ViewBuilder var typeOutSection: some View {
        Section {
            Toggle(isOn: $model.config.typeOut) {
                titled(.typeOut)
            }
            .settingsRow(.typeOut, shown: model.spot)
            if model.config.typeOut {
                LabeledContent(tr("打字速度", "Typing speed")) {
                    HStack(spacing: 8) {
                        Text(tr("慢", "Slow")).font(.caption).foregroundStyle(.secondary)
                        Slider(value: Binding(get: { TypeOut.position(of: model.config.typeOutRate) },
                                              set: { model.config.typeOutRate = Self.roundedRate(TypeOut.rate(at: $0)) }))
                            .frame(width: 180)
                        Text(tr("快", "Fast")).font(.caption).foregroundStyle(.secondary)
                        Text(Self.rateLabel(model.config.typeOutRate)).monospacedDigit().frame(minWidth: 92, alignment: .trailing)
                    }
                }
                Toggle(tr("忽快忽慢（像真人打字）", "Speed up and slow down (like a person)"), isOn: $model.config.typeOutVaries)
                Toggle(isOn: $model.config.typeOutMistakes) {
                    explained(tr("偶尔打错再改", "Make occasional typos and fix them"), Self.typoNote)
                }
            }
        }
        .disabled(!model.canSave)
    }

    static var typoNote: String {
        tr("偶尔按到旁边的键或多打一个字母，马上改回来，终端里不打错；打完的文字一字不差。",
           "Now and then a neighboring key or a doubled letter, fixed at once and never in a terminal: the text ends up exactly the result.")
    }
}

struct UpdateLinkRow: View {
    @ObservedObject var updates: UpdateController
    @ObservedObject var model: SettingsModel
    let open: () -> Void

    var body: some View {
        SettingsLinkRow(title: SettingsSpot.updates.title, note: nil, value: value, open: open)
    }

    private var value: String {
        switch updates.state {
        case let .available(manifest): return UpdateText.available(manifest.version)
        case .downloading, .installing: return tr("正在更新…", "Updating…")
        case .failed: return tr("没有成功", "Didn't finish")
        case .idle, .upToDate, .checking, .needsNewerSystem: return standing
        }
    }

    private var standing: String {
        guard model.config.checkForUpdates else { return tr("不自动检查", "Not checked automatically") }
        return model.config.sendsInstallID ? tr("每天检查，附匿名安装 ID", "Checked daily, with an anonymous install ID") : tr("每天检查", "Checked daily")
    }
}

struct InstallIDSection: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section {
            Toggle(isOn: $model.config.sendsInstallID) {
                titled(.installID)
            }
            .settingsRow(.installID, shown: model.spot)
        }
        .disabled(!model.canSave)
        .onChange(of: model.config.sendsInstallID) {
            model.save()
            if !model.config.sendsInstallID { UpdateController.shared.forgetInstallID() }
        }
    }
}
