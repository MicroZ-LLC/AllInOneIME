import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
final class InputSourceStatus: ObservableObject {
    static let shared = OffMainPublishLog.watched(InputSourceStatus())

    @Published var needsAdding = false
    var whenAdded: (() -> Void)?
    var isAppActive: () -> Bool = { NSApp.isActive }
    var isInstalled = UpdateLocations.runningIsInstalled
    var check = InputSourceCheck.system(id: InputSourceRegistrar.sourceID, bundle: Bundle.main.bundleURL)
    var enabled: () -> Void = {
        IdentityFinish.queue.async {
            let finish = IdentityFinish.system(say: { line in log.notice("\(line, privacy: .public)") })
            if finish.waitsForInputSource { _ = finish.run() }
        }
    }
    private var known: Bool?
    private var waitingToKnow: [(Bool) -> Void] = []
    private var activeLooks = 0
    private var observer: NSObjectProtocol?

    static let keyboardSettings = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!

    private init() {}

    func start() {
        refresh(appActive: false)
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                                          queue: .main) { _ in
            MainActor.assumeIsolated { InputSourceStatus.shared.refresh(appActive: true) }
        }
    }

    func textFieldActivated() {
        if needsAdding { refresh(appActive: false) }
    }

    func refresh(appActive: Bool) {
        guard isInstalled else {
            needsAdding = false
            return
        }
        if appActive { activeLooks += 1 }
        check.isEnabled { [weak self] on in self?.found(on, appActive: appActive) }
    }

    func whenKnown(_ body: @escaping (Bool) -> Void) {
        guard isInstalled else { return body(true) }
        guard let known else { return waitingToKnow.append(body) }
        body(known)
    }

    private func found(_ on: Bool, appActive: Bool) {
        let back = appActive || activeLooks > 0
        if appActive { activeLooks -= 1 }
        if needsAdding == on { needsAdding = !on }
        let before = known
        known = on
        defer { tellWaiting(on) }
        guard on else {
            if before != false { log.notice("input source: not enabled; About shows the step to add it") }
            return
        }
        guard before != true else { return }
        if before == false { log.notice("input source: enabled") }
        enabled()
        if before == false, back, isAppActive(), let whenAdded {
            self.whenAdded = nil
            whenAdded()
        }
    }

    private func tellWaiting(_ on: Bool) {
        let waiting = waitingToKnow
        waitingToKnow = []
        for body in waiting { body(on) }
    }

    static var title: String {
        tr("还差一步：添加 AllInOneIME —— 系统设置 → 键盘 → 输入法 → + → 英语 → AllInOneIME",
           "One step left: add AllInOneIME — System Settings → Keyboard → Input Sources → + → English → AllInOneIME")
    }

    static var steps: String {
        tr("加好之前用不了 AllInOneIME 打字，而新的输入法只能由你自己添加。英语下面找不到它的话，先退出登录或重启 Mac 再加。",
           "AllInOneIME can't type until it's added, and only you can add it. If it isn't listed under English, log out or restart your Mac first.")
    }

    static var thenChoose: String {
        tr("加好以后，在菜单栏的输入法菜单里选它。", "Once it's added, choose it in the Input menu in the menu bar.")
    }

    static var button: String { tr("打开键盘设置", "Open Keyboard Settings") }
}

struct InputSourceStepSection: View {
    @ObservedObject var status: InputSourceStatus

    var body: some View {
        if status.needsAdding {
            BlockSection {
                LabeledContent {
                    Button(InputSourceStatus.button) { NSWorkspace.shared.openWithoutWaiting(InputSourceStatus.keyboardSettings) }
                        .buttonStyle(.borderedProminent)
                } label: {
                    Label {
                        titled(InputSourceStatus.title, InputSourceStatus.steps + "\n" + InputSourceStatus.thenChoose)
                    } icon: {
                        Image(systemName: "keyboard").foregroundStyle(Color.orange)
                    }
                }
            }
        }
    }
}
