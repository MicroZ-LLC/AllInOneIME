import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation

struct MagicKeyVerdict: Equatable {
    var chord: KeyShortcut?
    var text: String
    var isProblem: Bool
    var buttons: [MagicKeyFlow.Button]
    var opens: MagicKeyOpening?
}

enum MagicKeyOpening: Equatable {
    case raycast
    case alfred
    case keyboardShortcuts

    var title: String {
        switch self {
        case .raycast: return MagicKeyPopoverText.open("Raycast")
        case .alfred: return MagicKeyPopoverText.open("Alfred Preferences")
        case .keyboardShortcuts: return MagicKeyPopoverText.openKeyboardShortcuts
        }
    }

    func perform() {
        let workspace = NSWorkspace.shared
        switch self {
        case .raycast: open(LauncherHotkeys.raycastID)
        case .alfred: open("com.runningwithcrayons.Alfred-Preferences")
        case .keyboardShortcuts:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { workspace.open(url) }
        }
    }

    private func open(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct MagicKeyConfirmation: Equatable {
    var chord: KeyShortcut
    var ids: [Int]
    var names: [String]
}

@MainActor
final class MagicKeyDialog: ObservableObject {
    enum Stage: Equatable {
        case idle
        case recording
        case recordingCharacter
        case characterRefused(String)
        case checking(KeyShortcut)
        case verdict(MagicKeyVerdict)
    }

    @Published var stage = Stage.idle
    @Published var confirming: MagicKeyConfirmation?
    @Published var finished = false
    @Published var recommendedTakers: [MagicChordTaker]?

    let settings: SettingsModel
    private let listener = MagicChordListener()
    private let characterListener = MagicCharacterListener()
    private let unseenChord: any UnseenChordStore = UserDefaultsUnseenChordStore()
    private var takers: [MagicChordTaker] = []
    private var modifier: Key.ModifierKind?

    init(settings: SettingsModel) {
        self.settings = settings
    }

    var language: String { UIText.language }

    var shownChord: KeyShortcut? {
        switch stage {
        case .idle, .recording, .recordingCharacter, .characterRefused: return settings.config.magicChord
        case let .checking(chord): return chord
        case let .verdict(verdict): return verdict.chord ?? settings.config.magicChord
        }
    }

    var suggestion: KeyShortcut? {
        recommendedTakers.flatMap {
            MagicChord.suggestion(actionKey: settings.config.actionKey, takers: $0, current: settings.config.magicChord, shown: shownChord)
        }
    }

    func lookUpRecommended() {
        guard !MagicChordStatus.shared.frozen else { return }
        MagicChordStatus.queue.async {
            let source = RememberedChordTakers(live: MacChordTakers.system, unseen: UserDefaultsUnseenChordStore())
            let found = source.takers(of: MagicChord.recommended)
            Task { @MainActor in self.recommendedTakers = found }
        }
    }

    var allowsRemove: Bool {
        switch stage {
        case .idle, .recordingCharacter, .characterRefused: return true
        case .recording, .checking, .verdict: return false
        }
    }

    func startRecording() {
        guard stage != .recording else { return }
        characterListener.stop()
        stage = .recording
        listener.start { [weak self] state, modifier in self?.heard(state, modifier: modifier) }
    }

    func cancelRecording() {
        guard stage == .recording else { return }
        listener.stop()
        stage = .idle
    }

    func cancelEitherRecording() {
        cancelRecording()
        cancelRecordingCharacter()
    }

    func stopListening() {
        listener.stop()
        characterListener.stop()
        switch stage {
        case .recording, .recordingCharacter, .characterRefused: stage = .idle
        default: break
        }
    }

    func startRecordingCharacter() {
        guard stage != .recordingCharacter else { return }
        listener.stop()
        stage = .recordingCharacter
        characterListener.start { [weak self] state in self?.heardCharacter(state) }
    }

    func cancelRecordingCharacter() {
        guard stage == .recordingCharacter else { return }
        characterListener.stop()
        stage = .idle
    }

    func chooseNone() {
        guard settings.config.magicChord != nil, settings.config.commandTriggerOn else { return }
        characterListener.stop()
        settings.config.commandTriggerOn = false
        settings.save()
        finished = true
    }

    func chooseCharacter() {
        guard settings.config.magicChord != nil, !settings.config.commandTriggerOn else { return }
        characterListener.stop()
        settings.config.commandTriggerOn = true
        settings.save()
        finished = true
    }

    private func heardCharacter(_ state: MagicCharacterRecorder.State) {
        switch state {
        case let .recorded(character):
            stage = .idle
            guard character != settings.config.commandTrigger || !settings.config.commandTriggerOn else { return }
            settings.config.chooseCommandTrigger(character)
            settings.save()
            finished = true
        case let .refused(typed, problem): stage = .characterRefused(problem.message(typed: typed, language: language))
        case .cancelled: stage = .idle
        case .idle, .recording: break
        }
    }

    private func stopRecorders() {
        listener.stop()
        characterListener.stop()
        if stage == .recording || stage == .recordingCharacter { stage = .idle }
    }

    func recordRecommended() {
        stopRecorders()
        begin(MagicChord.recommended, unseen: false)
    }

    func removeChord() {
        stopRecorders()
        unseenChord.save(nil)
        settings.config.magicChord = nil
        UIText.magicChord = nil
        settings.save()
        stage = .idle
        MagicChordStatus.shared.recheck(model: settings)
    }

    func tryAnother() {
        stage = .idle
        startRecording()
    }

    func tryAnotherCharacter() {
        stage = .idle
        startRecordingCharacter()
    }

    func useAnyway() {
        guard case let .verdict(verdict) = stage, let chord = verdict.chord else { return }
        switch MagicKeyFlow.useAnyway(takers) {
        case let .confirmTurnOff(ids, names): confirming = MagicKeyConfirmation(chord: chord, ids: ids, names: names)
        case .saveOnly: saveAndGuide(chord)
        }
    }

    func turnOff(_ confirmation: MagicKeyConfirmation) {
        confirming = nil
        let chord = confirmation.chord, ids = confirmation.ids, actionKey = settings.config.actionKey
        MagicChordStatus.queue.async {
            let preferences = SystemSymbolicHotkeyWriter.allHotkeys()
            var failed = false
            do {
                _ = try MagicChordSwitches.system.turnOff(ids: ids, for: chord) {
                    SymbolicHotkeys.parameters(id: $0, preferences: preferences) ?? SymbolicHotkeys.defaultParameters(id: $0)
                }
            } catch {
                failed = true
            }
            let remaining = MacChordTakers.system.takers(of: chord)
            let result = MagicChord.check(chord, actionKey: actionKey, takers: remaining)
            Task { @MainActor in self.turnedOff(chord, result: result, failed: failed, names: confirmation.names) }
        }
    }

    private func turnedOff(_ chord: KeyShortcut, result: MagicChordCheck, failed: Bool, names: [String]) {
        saveChord(chord)
        var stillTurnable = false
        if case let .taken(takers) = result { stillTurnable = takers.contains(where: \.canTurnOff) }
        if failed || stillTurnable {
            let text = MagicKeyText.turnOffFailed(chord: chord, names: names.joined(separator: ", "), language: language)
            stage = .verdict(MagicKeyVerdict(chord: chord, text: text, isProblem: true, buttons: [],
                                             opens: .keyboardShortcuts))
            MagicChordStatus.shared.check = result
        } else {
            finished = true
        }
    }

    private func heard(_ state: MagicChordRecorder.State, modifier: Key.ModifierKind?) {
        self.modifier = modifier
        switch state {
        case let .recorded(chord): begin(chord, unseen: false)
        case let .unseen(chord?): begin(chord, unseen: true)
        case .unseen(nil): showUnknown()
        case .cancelled: stage = .idle
        case .idle, .recording: break
        }
    }

    private func showUnknown() {
        let reason = MagicChordTaker(kind: .unknownApp, name: "").reason(nil, modifier: modifier, language: language)
        stage = .verdict(MagicKeyVerdict(chord: nil, text: reason, isProblem: true, buttons: [.tryAnother], opens: nil))
    }

    private func begin(_ chord: KeyShortcut, unseen: Bool) {
        let actionKey = settings.config.actionKey, language = self.language
        stage = .checking(chord)
        if let problem = MagicChord.problem(chord, actionKey: actionKey) {
            MagicChordStatus.queue.async {
                let source = RememberedChordTakers(live: MacChordTakers.system, unseen: UserDefaultsUnseenChordStore())
                let recommended = source.takers(of: MagicChord.recommended)
                Task { @MainActor in
                    guard self.stage == .checking(chord) else { return }
                    self.recommendedTakers = recommended
                    self.stage = .verdict(MagicKeyVerdict(chord: chord, text: problem.message(chord, language: language, suggesting: self.suggestion),
                                                          isProblem: true, buttons: MagicKeyFlow.buttons(for: .refused(problem)), opens: nil))
                }
            }
            return
        }
        MagicChordStatus.queue.async {
            var found = MacChordTakers.system.takers(of: chord)
            if unseen && found.isEmpty { found = [MagicChordTaker(kind: .unknownApp, name: "")] }
            let result = MagicChord.check(chord, actionKey: actionKey, takers: found)
            Task { @MainActor in self.checked(chord, result) }
        }
    }

    private func checked(_ chord: KeyShortcut, _ result: MagicChordCheck) {
        guard stage == .checking(chord) else { return }
        guard case let .taken(takers) = result else {
            saveChord(chord)
            finished = true
            return
        }
        self.takers = takers
        let reasons = takers.map { $0.reason(chord, modifier: modifier, language: language) }
        stage = .verdict(MagicKeyVerdict(chord: chord, text: MagicKeyText.sentences(reasons, language: language), isProblem: true,
                                         buttons: MagicKeyFlow.buttons(for: result), opens: nil))
    }

    private func saveAndGuide(_ chord: KeyShortcut) {
        saveChord(chord, evidence: takers.contains { $0.kind == .unknownApp })
        guard let taker = takers.first else { return }
        let opens: MagicKeyOpening
        switch taker.kind {
        case let .app(bundleID): opens = bundleID == LauncherHotkeys.raycastID ? .raycast : .alfred
        case .systemHotkey, .system, .unknownApp: opens = .keyboardShortcuts
        }
        let guidance = MagicKeyText.savedGuidance(chord: chord, taker: taker, language: language)
        stage = .verdict(MagicKeyVerdict(chord: chord, text: guidance, isProblem: false, buttons: [],
                                         opens: taker.kind == .unknownApp ? nil : opens))
        MagicChordStatus.shared.check = .taken(takers)
    }

    private func saveChord(_ chord: KeyShortcut, evidence: Bool = false) {
        unseenChord.save(evidence ? chord : nil)
        settings.config.magicChord = chord
        UIText.magicChord = chord
        settings.save()
        MagicChordStatus.shared.recheck(model: settings)
    }
}
