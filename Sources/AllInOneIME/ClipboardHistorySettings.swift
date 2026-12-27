import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct ClipboardHistorySection: View {
    @ObservedObject var model: SettingsModel
    var showsTitle = true
    @State private var access = ClipboardHistoryShared.access
    @State private var cleared = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.config.clipboardHistoryOn }, set: { model.setClipboardHistory($0) })) {
                titled(.clipboardHistory)
            }
            .settingsRow(.clipboardHistory, shown: model.spot)
            if model.config.clipboardHistoryOn {
                let kept = model.config.clipboardHistoryKept
                if kept != Config.defaultClipboardHistoryLimit {
                    RestoreDefaultRow(
                        title: tr("保留最近 \(kept) 条", "Keep the last \(kept)"),
                        note: RestoreDefaultRow.defaultIs("\(Config.defaultClipboardHistoryLimit)")
                    ) {
                        model.setClipboardHistoryLimit(Config.defaultClipboardHistoryLimit)
                    }
                }
                if access != .allowed { permission }
                HStack {
                    Text(tr("只存在这台 Mac 上，不同步，也不发给 AI。", "Kept on this Mac only: never synced, never sent to an AI."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if cleared { Text(tr("已清除", "Cleared")).font(.callout).foregroundStyle(.secondary) }
                    Button(tr("清除历史", "Clear History")) {
                        model.clearClipboardHistory()
                        cleared = true
                    }
                }
            }
        } header: {
            if showsTitle { SectionTitle(tr("剪贴板历史", "Clipboard History"), icon: SettingsPage.common.icon) }
        }
        .disabled(!model.canSave)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).receive(on: RunLoop.main)) { _ in
            access = ClipboardHistoryShared.access
        }
    }

    private var permission: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(
                tr(
                    "没在记录：在「隐私与安全性」→「从其他App粘贴」里把 AllInOneIME 设成「允许」（没列出的话，先在输入框里按一次 \(Platform.current.terms.paste)）。",
                    "Not recording: set AllInOneIME to Allow in Privacy & Security → Paste from Other Apps (not listed yet? press \(Platform.current.terms.paste) in a text field once)."
                ),
                systemImage: "exclamationmark.triangle"
            )
            .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(tr("打开「隐私与安全性」…", "Open Privacy & Security…")) { ClipboardHistoryShared.openPrivacyPage() }
        }
    }
}

extension SettingsModel {
    func setClipboardHistory(_ on: Bool) {
        config.clipboardHistory = on ? nil : false
        save()
        if store.persists { ClipboardHistoryShared.apply(config) }
    }

    func setClipboardHistoryLimit(_ limit: Int) {
        let kept = min(max(limit, Config.clipboardHistoryLimits.lowerBound), Config.clipboardHistoryLimits.upperBound)
        config.clipboardHistoryLimit = kept == Config.defaultClipboardHistoryLimit ? nil : kept
        save()
        if store.persists { ClipboardHistoryShared.apply(config) }
    }

    func clearClipboardHistory() {
        if store.persists { ClipboardHistoryShared.clear() }
    }
}
