import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Carbon
import Combine
import SwiftUI

@MainActor
final class StartModel: ObservableObject {
    static let stepCount = 4

    @Published private(set) var step = 1
    @Published private(set) var sourceName = ""
    @Published private(set) var sourceAdded = true

    private let defaults: UserDefaults
    private let ourSourceID: String

    static let examples = ["200*15%", "明天下午三点开会", "safari"]

    init(defaults: UserDefaults, ourSourceID: String) {
        self.defaults = defaults
        self.ourSourceID = ourSourceID
    }

    func start(currentSourceID: String?) {
        step = currentSourceID == ourSourceID ? 2 : 1
    }

    func inputSourceChanged(to id: String?) {
        guard id == ourSourceID else { return }
        sourceAdded = true
        if step == 1 { step = 2 }
    }

    func inputSourceAdded(_ added: Bool) { sourceAdded = added }

    func inputSourcesChanged(added: Bool, switchTo: () -> Void) {
        let justAdded = added && !sourceAdded && step == 1
        inputSourceAdded(added)
        if justAdded { switchTo() }
    }

    func showSourceName(_ name: String?) { sourceName = name ?? "" }

    func permissionsDone() { if step == 2 { step = 3 } }

    func signedIn() { if step == 3 { step = 4 } }

    func aiReady(_ ready: Bool) { if ready, step == 3 { step = 4 } }

    func later() { if step == 3 { step = 4 } }

    func close() { StartWindow.markSeen(defaults) }

    struct TryField: Equatable { var preset: String; var typed: String }

    static func tryField(trigger: String, example: String?) -> TryField {
        TryField(preset: "", typed: trigger + (example ?? ""))
    }

    static func fieldText(trigger: String, example: String?) -> String { tryField(trigger: trigger, example: example).typed }

    static func hasDefaultAction(step: Int) -> Bool { step != 4 }

    enum TryInput: Equatable {
        case keys
        case text
    }

    private(set) var triggerTyped = false
    @Published private(set) var triggerAsks = 0
    @Published private(set) var keysAllowed = true

    static func tryInput(example: String?, step: Int, windowIsKey: Bool, typed: Bool, trusted: Bool) -> TryInput? {
        if example == nil, step != 4 || typed { return nil }
        guard trusted else { return .text }
        return windowIsKey ? .keys : nil
    }

    func windowBecameKey(trusted: Bool) {
        keysAllowed = trusted
        if Self.tryInput(example: nil, step: step, windowIsKey: true, typed: triggerTyped, trusted: trusted) != nil { triggerAsks += 1 }
    }

    func triggerWasTyped() { triggerTyped = true }

    struct Stroke: Equatable {
        var keyCode: UInt16
        var shift: Bool
        var characters: String
        var held: Modifiers = []

        static let escape = Stroke(keyCode: VirtualKey.escape, shift: false, characters: "")
    }

    static func strokes(for typed: String, cancelFirst: Bool, chord: KeyShortcut? = nil) -> [Stroke] {
        let opens = chord.map { [Stroke(keyCode: $0.keyCode, shift: false, characters: "", held: $0.modifiers)] } ?? []
        return (cancelFirst ? [Stroke.escape, .escape] : []) + opens + typed.map(stroke)
    }

    static func shouldCancelFirst(example: String?) -> Bool { example != nil }

    private static func stroke(_ character: Character) -> Stroke {
        let lower = character.lowercased()
        if lower.count == 1, let key = lower.first, let code = keys[key] {
            return Stroke(keyCode: code, shift: character != key, characters: String(character))
        }
        if let code = shifted[character] { return Stroke(keyCode: code, shift: true, characters: String(character)) }
        return Stroke(keyCode: KeyEvent.noKeyCode, shift: false, characters: String(character))
    }

    private static let keys: [Character: UInt16] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07, "c": 0x08, "v": 0x09,
        "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10, "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14,
        "4": 0x15, "6": 0x16, "5": 0x17, "=": 0x18, "9": 0x19, "7": 0x1A, "-": 0x1B, "8": 0x1C, "0": 0x1D, "]": 0x1E,
        "o": 0x1F, "u": 0x20, "[": 0x21, "i": 0x22, "p": 0x23, "l": 0x25, "j": 0x26, "'": 0x27, "k": 0x28, ";": 0x29,
        "\\": 0x2A, ",": 0x2B, "/": 0x2C, "n": 0x2D, "m": 0x2E, ".": 0x2F, " ": 0x31, "`": 0x32,
    ]
    private static let shifted: [Character: UInt16] = [
        "!": 0x12, "@": 0x13, "#": 0x14, "$": 0x15, "^": 0x16, "%": 0x17, "+": 0x18, "(": 0x19, "&": 0x1A, "_": 0x1B,
        "*": 0x1C, ")": 0x1D, "}": 0x1E, "{": 0x21, "\"": 0x27, ":": 0x29, "|": 0x2A, "<": 0x2B, "?": 0x2C, ">": 0x2F,
        "~": 0x32,
    ]
}

@MainActor
enum StartWindow {
    static let seenKey = "startSeen"
    static let showNotification = "com.allinoneime.inputmethod.showStart"

    private static var window: NSWindow?
    private static var listening: NSObjectProtocol?
    private static var observers: [NSObjectProtocol] = []
    private static var signIn: AnyCancellable?
    private static var ready: AnyCancellable?
    private static var comingBack: Task<Void, Never>?
    private(set) static var shownAt: Date?

    static var isKey: Bool { NSApp.isActive && window != nil && NSApp.keyWindow === window }

    static var isOpen: Bool { window != nil }

    private(set) static var keysAsked = 0

    static func askKeys() -> Int {
        dropKeys()
        return keysAsked
    }

    static func dropKeys() {
        keysAsked += 1
        StartFieldSettle.cancel()
    }

    nonisolated static func shouldShow(_ defaults: UserDefaults) -> Bool { !defaults.bool(forKey: seenKey) }

    nonisolated static func markSeen(_ defaults: UserDefaults) { defaults.set(true, forKey: seenKey) }

    static func launched(start: Bool, settings: Bool) {
        listening = DistributedNotificationCenter.default().addObserver(forName: Notification.Name(showNotification),
                                                                        object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { show() }
        }
        guard start || settings else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if start {
                    show()
                } else {
                    UpdateController.shared.whenFirstShown { first in
                        if first != .inputSourceStep { SettingsWindow.shared.show() }
                    }
                }
            }
        }
    }

    static func show() {
        guard shouldShow(.standard) else {
            SettingsWindow.shared.show()
            return
        }
        shownAt = Date()
        EditMenu.install()
        if let window {
            bringToFront(window)
            return
        }
        let model = OffMainPublishLog.watched(StartModel(defaults: .standard, ourSourceID: InputSourceRegistrar.sourceID))
        let settings = SettingsWindow.shared.settings
        model.start(currentSourceID: InputSourceRegistrar.currentSourceID())
        model.showSourceName(currentSourceName())
        model.inputSourceAdded(sourceAdded())
        let host = NSHostingController(rootView: StartView(model: model, settings: settings))
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.title = tr("开始使用 AllInOneIME", "Get started with AllInOneIME")
        window.setContentSize(StartView.size)
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                model.showSourceName(currentSourceName())
                model.inputSourceChanged(to: InputSourceRegistrar.currentSourceID())
            }
        })
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.inputSourcesChanged(added: sourceAdded(), switchTo: { comeBackSwitched(model) }) }
        })
        signIn = settings.$account.receive(on: RunLoop.main).sink { account in
            if account != nil { MainActor.assumeIsolated { model.signedIn() } }
        }
        let changes = settings.objectWillChange.merge(with: settings.aws.objectWillChange, model.$step.map { _ in })
        ready = changes.receive(on: RunLoop.main).sink { _ in
            MainActor.assumeIsolated {
                model.aiReady(settings.aiFacts.status(settings.config.ai, config: settings.config).isReady)
            }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window,
                                                                queue: .main) { _ in
            MainActor.assumeIsolated {
                refreshAI(settings, step: model.step)
                model.windowBecameKey(trusted: AXIsProcessTrusted())
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                                queue: .main) { _ in
            MainActor.assumeIsolated { closed(model) }
        })
        bringToFront(window)
    }

    static func comeBack() {
        guard let window else { return }
        bringToFront(window)
        comingBack?.cancel()
        comingBack = Task {
            for look in 0..<8 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, window === self.window else { return }
                if SystemSettings.covers(window) || look < 3 && !NSApp.isActive { bringToFront(window) }
            }
        }
    }

    nonisolated static func backInFront(ifAsked asks: Bool, after asking: @Sendable () async throws -> Void) async throws {
        guard asks, await isKey else { return try await asking() }
        var failure: Error?
        do { try await asking() } catch { failure = error }
        await comeBackToStay()
        if let failure { throw failure }
    }

    private static func comeBackToStay() async {
        comeBack()
        await Steady.wait { window.map { isKey && !SystemSettings.covers($0) } ?? true }
    }

    static func lookForOurs(_ model: StartModel) {
        if sourceAdded() { model.inputSourcesChanged(added: true) { comeBackSwitched(model) } }
    }

    static func stayBehindSettings() { comingBack?.cancel() }

    private static func comeBackSwitched(_ model: StartModel) {
        comeBack()
        switchToOurs(for: model)
    }

    static func switchToOurs(for model: StartModel, tries: Int = 5) {
        guard model.step == 1, InputSourceRegistrar.currentSourceID() != InputSourceRegistrar.sourceID else { return }
        let selected = InputSourceRegistrar.select()
        log.notice("start: switching to our input source (\(selected ? "asked" : "refused", privacy: .public))")
        guard tries > 1 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard window != nil else { return }
            switchToOurs(for: model, tries: tries - 1)
        }
    }

    private static func bringToFront(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    static func close() { window?.close() }

    private static func closed(_ model: StartModel) {
        model.close()
        dropKeys()
        AccessibilityStepsPanel.close()

        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        observers = []
        (signIn, ready) = (nil, nil)
        window = nil
    }

    private static func refreshAI(_ settings: SettingsModel, step: Int) {
        settings.reloadIfChangedOffMain {
            settings.refreshKeys()
            settings.refreshAccount()
            settings.aws.refresh(profile: settings.config.awsProfile)
            settings.sessionAvailability = ClaudeSessionMac.managers.mapValues(\.availability)
            if step == 3 { settings.pickedCLIShownAgain() }
        }
    }

    private static func sourceAdded() -> Bool {
        !InputSourceStatus.shared.isInstalled || InputSourceCheck.isEnabledNow(InputSourceRegistrar.sourceID)
    }

    private static func currentSourceName() -> String? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return InputSourceRegistrar.string(current, kTISPropertyLocalizedName)
    }
}
