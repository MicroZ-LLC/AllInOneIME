import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct UpdateSection: View {
    @ObservedObject var updates: UpdateController
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section {
            if let result = updates.lastResult {
                resultRow(result)
                if result.ok { notesRow(updates.releaseNotes(for: result.to)) }
            }
            status
            Toggle(
                isOn: Binding(
                    get: { model.config.checkForUpdates },
                    set: {
                        model.config.checkForUpdates = $0; model.save()
                    })
            ) {
                titled(
                    tr("自动检查更新", "Check for updates automatically"),
                    tr(
                        "每天在后台看一次有没有新版本，有就在这里和菜单栏面板里提一句。",
                        "Once a day, in the background; a new version is mentioned here and in the menu bar panel."))
            }
            .disabled(!model.canSave)
            if model.config.checkForUpdates {
                Toggle(
                    isOn: Binding(
                        get: { model.config.installsUpdates },
                        set: {
                            model.config.installsUpdates = $0; model.save()
                        })
                ) {
                    titled(
                        tr("自动安装更新", "Install updates automatically"),
                        tr(
                            "在后台下载、检查，等你不打字的时候再装；关掉以后，只有你点「更新」才会安装。",
                            "Downloaded and checked in the background, then installed while you aren't typing. When off, an update is only installed when you click Update."
                        ))
                }
                .disabled(!model.canSave)
            }
            if model.config.checkForUpdates, !model.config.notifiesUpdates {
                RestoreDefaultRow(
                    title: tr("有新版本时通知我", "Notify me when a new version is out") + tr("：", ": ") + tr("关", "Off"),
                    note: RestoreDefaultRow.defaultIs(tr("开", "On"))
                ) {
                    model.config.notifiesUpdates = true
                    model.save()
                }
                .disabled(!model.canSave)
            }
        } header: {
            Text(tr("更新", "Updates")).font(.system(size: 14, weight: .medium)).foregroundStyle(.primary).padding(.top, 6)
        }
    }

    @ViewBuilder private var status: some View {
        let now = updates.now()
        switch updates.state {
        case .idle, .upToDate:
            LabeledContent {
                Button(tr("检查更新", "Check for Updates")) { updates.check(userInitiated: true) }
            } label: {
                titled(
                    updates.state == .upToDate ? tr("已经是最新版本", "AllInOneIME is up to date") : tr("软件更新", "Software Update"),
                    UpdateText.checked(updates.lastChecked, now: now))
            }
        case .checking:
            LabeledContent {
                ProgressView().controlSize(.small)
            } label: {
                titled(tr("正在检查更新…", "Checking for updates…"), UpdateText.checked(updates.lastChecked, now: now))
            }
        case let .available(m):
            LabeledContent {
                Button(updates.updatesInPlace ? tr("更新到 \(m.version)", "Update to \(m.version)") : tr("下载…", "Download…")) {
                    updates.install()
                }
                .buttonStyle(.borderedProminent)
            } label: {
                titled(
                    UpdateText.available(m.version),
                    details(
                        m,
                        extra: updates.updatesInPlace
                            ? tr(
                                "下载、校验后安装，输入法自动重启；设置、语言包、学到的词和扩展都保留。",
                                "Downloaded, verified and installed; the input method restarts by itself. Your settings, language packs, learned words and extensions stay."
                            )
                            : tr(
                                "这份不是装好的那份（~/Library/Input Methods），请下载安装程序。",
                                "This copy isn't the installed one (~/Library/Input Methods); download the installer instead.")))
            }
            notesLink(m)
        case let .needsNewerSystem(m):
            LabeledContent {
                Button(tr("检查更新", "Check for Updates")) { updates.check(userInitiated: true) }
            } label: {
                titled(
                    tr(
                        "AllInOneIME \(m.version) 需要 macOS \(m.minimumSystemVersion) 或更新",
                        "AllInOneIME \(m.version) needs macOS \(m.minimumSystemVersion) or later"),
                    details(m, extra: UpdateText.checked(updates.lastChecked, now: now)))
            }
        case let .downloading(m, share):
            LabeledContent {
                ProgressView(value: share ?? 0).frame(width: 140)
            } label: {
                titled(
                    tr("正在下载 \(m.version)…", "Downloading \(m.version)…"),
                    share.map { tr("已下载 \(Int($0 * 100))%", "\(Int($0 * 100))% downloaded") } ?? tr("正在连接…", "Connecting…"))
            }
        case let .installing(m):
            LabeledContent {
                ProgressView().controlSize(.small)
            } label: {
                titled(
                    tr("正在安装 \(m.version)…", "Installing \(m.version)…"),
                    tr("AllInOneIME 马上重启，设置窗口会再打开。", "AllInOneIME restarts in a moment, and the settings window opens again."))
            }
        case let .failed(message, m):
            LabeledContent {
                Button(tr("重试", "Try Again")) {
                    if let m, case .available = updates.updater.availability(of: m) {
                        updates.install()
                    } else {
                        updates.check(userInitiated: true)
                    }
                }
            } label: {
                titled(
                    m.map { tr("没能更新到 \($0.version)", "Couldn't update to \($0.version)") } ?? tr("没能检查更新", "Couldn't check for updates"),
                    message)
            }
            .foregroundStyle(.primary)
            if let m { notesLink(m) }
        }
    }

    private func resultRow(_ result: UpdateResult) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    result.ok
                        ? tr("已从 \(result.from) 更新到 \(result.to)。", "Updated from \(result.from) to \(result.to).")
                        : tr(
                            "更新到 \(result.to) 没成功，仍是 \(result.from)：",
                            "The update to \(result.to) didn't go in; this is still \(result.from): ")
                            + (result.error ?? ""))
                if let failure = result.launchError {
                    Text(
                        tr(
                            "更新后它没能自己重新启动（\(failure)），是之后才启动的。",
                            "It didn't start again by itself after the update (\(failure)); it started later.")
                    )
                    .font(.callout).foregroundStyle(.secondary)
                }
                if SystemIdentity.moved(result) {
                    Text(UpdateText.moved).font(.callout).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(result.ok ? Color.green : Color.orange)
        }
    }

    private func notesLink(_ m: UpdateManifest) -> some View {
        notesRow(m.notesURL.flatMap(URL.init(string:)))
    }

    private func notesRow(_ notes: URL?) -> some View {
        LabeledContent(tr("更新内容", "Release notes")) {
            if let notes, notes.scheme == "https" {
                Link(tr("在 GitHub 上看", "Read on GitHub"), destination: notes)
            }
        }
    }

    private func details(_ m: UpdateManifest, extra: String) -> String {
        [m.summary(chinese: UIText.chinese), extra].compactMap { $0 }.joined(separator: "\n")
    }

    private func titled(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
