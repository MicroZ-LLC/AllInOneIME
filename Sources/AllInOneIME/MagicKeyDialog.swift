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
    var saved = false
    var warning = false
    var spoken: String?
    var detail: String?

    @MainActor
    static func taken(_ chord: KeyShortcut, takers: [MagicChordTaker], allowed: Bool, language: String) -> MagicKeyVerdict {
        let primary = MagicChordTaker.primary(takers)
        let text = ChordInlineText.fitting(primary?.name ?? "", width: MagicKeyLayout.popoverLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
            MagicKeyText.takenReason(chord: chord, takers: MagicChordTaker.renamingPrimary(of: takers, to: $0), language: language)
        }
        let buttons = MagicKeyFlow.buttons(for: .taken(takers))
        var verdict = MagicKeyVerdict(chord: chord, text: text, isProblem: true, buttons: buttons, opens: nil,
                                      spoken: MagicKeyText.takenReason(chord: chord, takers: takers, language: language))
        guard buttons.contains(.useAnyway), takers.contains(where: \.isApp) else { return verdict }
        let detail = allowed ? MagicKeyPopoverText.appKeepsElsewhere : MagicKeyPopoverText.needsAccessibility
        verdict.detail = detail
        verdict.opens = allowed ? nil : .accessibility
        verdict.spoken = verdict.spoken.map { MagicKeyText.sentences([$0, detail], language: language) }
        return verdict
    }
}

enum MagicKeyOpening: Equatable {
    case keyboardShortcuts
    case accessibility

    var title: String {
        switch self {
        case .keyboardShortcuts: return MagicKeyPopoverText.openKeyboardShortcuts
        case .accessibility: return tr("允许", "Allow")
        }
    }

    @MainActor
    func perform() {
        switch self {
        case .keyboardShortcuts:
            guard let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") else { return }
            NSWorkspace.shared.open(url)
        case .accessibility:
            StartPermissionsCard.promptForAccessibility()
        }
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
    private let chordTakers: any MagicChordTakers
    private var takers: [MagicChordTaker] = []

    init(settings: SettingsModel, chordTakers: any MagicChordTakers = MacChordTakers.system) {
        self.settings = settings
        self.chordTakers = chordTakers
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
        if case let .verdict(verdict) = stage, verdict.chord == nil { return nil }
        return recommendedTakers.flatMap {
            MagicChord.suggestion(actionKey: settings.config.actionKey, takers: $0, current: settings.config.magicChord, shown: shownChord)
        }
    }

    func lookUpRecommended() {
        MagicChordStatus.queue.async { [chordTakers] in
            let found = chordTakers.takers(of: MagicChord.recommended)
            Task { @MainActor in self.recommendedTakers = found }
        }
    }

    var allowsRemove: Bool {
        switch stage {
        case .idle, .recordingCharacter, .characterRefused: return true
        case let .verdict(verdict): return verdict.saved
        case .recording, .checking: return false
        }
    }

    func startRecording() {
        guard stage != .recording else { return }
        characterListener.stop()
        stage = .recording
        listener.start { [weak self] state in self?.heard(state) }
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
        case let .verdict(verdict) where !verdict.saved && confirming == nil: stage = .idle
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
        stage = .idle
        finished = true
    }

    func chooseCharacter() {
        guard settings.config.magicChord != nil, !settings.config.commandTriggerOn else { return }
        characterListener.stop()
        settings.config.commandTriggerOn = true
        settings.save()
        stage = .idle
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
        let turnOff = MagicKeyFlow.useAnyway(takers)
        guard !turnOff.ids.isEmpty else {
            saveChord(chord)
            stage = .idle
            finished = true
            return
        }
        confirming = MagicKeyConfirmation(chord: chord, ids: turnOff.ids, names: turnOff.names)
    }

    func turnOff(_ confirmation: MagicKeyConfirmation) {
        confirming = nil
        stopRecorders()
        stage = .checking(confirmation.chord)
        let chord = confirmation.chord, ids = confirmation.ids, actionKey = settings.config.actionKey
        MagicChordStatus.queue.async { [chordTakers] in
            var failed = false
            do {
                _ = try MagicChordSwitches.system.turnOff(ids: ids, for: chord) {
                    SymbolicHotkeys.defaultParameters(id: $0)
                }
            } catch {
                failed = true
            }
            let remaining = chordTakers.takers(of: chord)
            let result = MagicChord.check(chord, actionKey: actionKey, takers: remaining)
            Task { @MainActor in self.turnedOff(chord, result: result, failed: failed, names: confirmation.names) }
        }
    }

    private func turnedOff(_ chord: KeyShortcut, result: MagicChordCheck, failed: Bool, names: [String]) {
        guard stage == .checking(chord) else {
            MagicChordStatus.shared.recheck(model: settings)
            return
        }
        saveChord(chord)
        var stillTurnable = false
        if case let .taken(takers) = result { stillTurnable = takers.contains(where: \.canTurnOff) }
        if failed || stillTurnable {
            let joined = names.joined(separator: ", "), language = self.language
            let text = ChordInlineText.fitting(joined, width: MagicKeyLayout.popoverWarningLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.turnOffFailed(chord: chord, names: $0, language: language)
            }
            let spoken = MagicKeyText.turnOffFailed(chord: chord, names: joined, language: language)
            stage = .verdict(MagicKeyVerdict(chord: chord, text: text, isProblem: true, buttons: [], opens: .keyboardShortcuts,
                                             saved: true, warning: true, spoken: spoken))
        } else {
            stage = .idle
            finished = true
        }
    }

    private func heard(_ state: MagicChordRecorder.State) {
        switch state {
        case let .recorded(chord): begin(chord, unseen: false)
        case let .unseen(chord?): begin(chord, unseen: true)
        case .unseen(nil): showUnknown()
        case .cancelled: stage = .idle
        case .idle, .recording: break
        }
    }

    private func showUnknown() {
        let text = MagicKeyText.nothingArrived(language: language)
        stage = .verdict(MagicKeyVerdict(chord: nil, text: text, isProblem: true, buttons: [.tryAnother], opens: nil))
    }

    private func begin(_ chord: KeyShortcut, unseen: Bool) {
        let actionKey = settings.config.actionKey
        if let problem = MagicChord.problem(chord, actionKey: actionKey) {
            let text = problem.message(chord, language: language)
            stage = .verdict(MagicKeyVerdict(chord: chord, text: text, isProblem: true,
                                             buttons: MagicKeyFlow.buttons(for: .refused(problem)), opens: nil))
            return
        }
        stage = .checking(chord)
        MagicChordStatus.queue.async { [chordTakers] in
            var found = chordTakers.takers(of: chord)
            if unseen && found.isEmpty { found = [MagicChordTaker(kind: .unknownApp, name: "")] }
            let result = MagicChord.check(chord, actionKey: actionKey, takers: found)
            Task { @MainActor in self.checked(chord, result) }
        }
    }

    private func checked(_ chord: KeyShortcut, _ result: MagicChordCheck) {
        guard stage == .checking(chord) else { return }
        guard case let .taken(takers) = result else {
            saveChord(chord)
            stage = .idle
            finished = true
            return
        }
        self.takers = takers
        stage = .verdict(.taken(chord, takers: takers, allowed: AXIsProcessTrusted(), language: language))
    }

    private func saveChord(_ chord: KeyShortcut) {
        settings.config.magicChord = chord
        UIText.magicChord = chord
        settings.save()
        MagicChordStatus.shared.recheck(model: settings)
    }
}
