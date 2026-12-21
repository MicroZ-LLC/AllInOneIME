import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
enum MagicKeyImages {
    struct Shot {
        var name: String
        var chord: KeyShortcut?
        var status: MagicChordCheck?
        var stage: MagicKeyDialog.Stage = .idle
        var characterOff = false
        var card = false
        var takers: [MagicChordTaker] = []
    }

    static let cardSize = NSSize(width: 720, height: 150)
    static let optionF5 = KeyShortcut(keyCode: 0x60, modifiers: .option, name: "⌥F5")
    static let controlA = KeyShortcut(keyCode: 0x00, modifiers: .control, name: "⌃A")
    static let commandJ = KeyShortcut(keyCode: 0x26, modifiers: .command, name: "⌘J")
    static let optionE = KeyShortcut(keyCode: 0x0E, modifiers: .option, name: "⌥E")
    static let inputSourceChord = KeyShortcut(keyCode: 0x31, modifiers: .control, name: "⌃Space")
    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")

    static func run(output: URL, chinese: Bool, dark: Bool, language chosen: String? = nil) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chosen ?? (chinese ? "zh" : "en")
        MagicChordStatus.shared.frozen = true
        let suffix = (dark ? "-dark" : "-light") + (chinese ? "-zh" : "") + (chosen.map { "-" + $0 } ?? "")
        for shot in shots(language: UIText.language) {
            render(shot, to: output.appendingPathComponent("built-\(shot.name)\(suffix).png"), appearance: dark ? .darkAqua : .aqua)
        }
        exit(0)
    }

    static func shots(language: String) -> [Shot] {
        let raycast = MagicChordTaker(kind: .app(bundleID: LauncherHotkeys.raycastID), name: "Raycast")
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: SymbolicHotkeys.displayName(id: 64, language: language))
        let notASymbol = Config.CommandTriggerProblem.notASymbol.message(typed: "a", language: language)
        let outlook = MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: "Microsoft Outlook (Work Profile)")
        let contoso = MagicChordTaker(kind: .app(bundleID: "com.contoso.remotedesktop"), name: "Contoso Remote Desktop Connection Manager Enterprise")
        let inputSource = MagicChordTaker(kind: .systemHotkey(ids: [60]), name: SymbolicHotkeys.displayName(id: 60, language: language))
        func refused(_ problem: MagicChordProblem, _ chord: KeyShortcut, takers: [MagicChordTaker] = []) -> Shot {
            let text = problem.message(chord, language: language)
            return verdictShot(refusedName(problem, chord, takers), chord: chord, text: text, check: .refused(problem), takers: takers)
        }
        func taken(_ name: String, _ taker: MagicChordTaker, _ chord: KeyShortcut) -> Shot {
            let text = ChordInlineText.fitting(taker.name, width: MagicKeyLayout.popoverLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
                MagicChordTaker(kind: taker.kind, name: $0).reason(chord, language: language)
            }
            return verdictShot(name, chord: chord, text: text, check: .taken([taker]), takers: MagicChord.isRecommended(chord) ? [taker] : [])
        }
        let cards = cardShots(raycast: raycast, outlook: outlook, contoso: contoso, inputSource: inputSource)
        let states = stateShots(raycast: raycast, notASymbol: notASymbol)
        let verdicts = [
            taken("popover-taken", spotlight, commandSpace),
            taken("popover-taken-app", raycast, MagicChord.recommended),
            taken("popover-taken-long-name", outlook, MagicChord.recommended),
            taken("popover-taken-longer-name", contoso, MagicChord.recommended),
            refused(.menuShortcut, commandJ),
            refused(.optionTypes, optionE),
            refused(.editingKey, controlA),
            refused(.menuShortcut, commandJ, takers: [raycast]),
            nothingArrived(language: language),
            turnOffFailed(spotlight, language: language),
        ]
        return cards + states + verdicts
    }

    private static func cardShots(raycast: MagicChordTaker, outlook: MagicChordTaker, contoso: MagicChordTaker,
                                  inputSource: MagicChordTaker) -> [Shot] {
        [
            Shot(name: "card-character", chord: nil, card: true),
            Shot(name: "card-chord", chord: MagicChord.recommended, card: true),
            Shot(name: "card-chord-other", chord: optionF5, card: true),
            Shot(name: "card-chord-none", chord: MagicChord.recommended, characterOff: true, card: true),
            Shot(name: "card-chord-taken", chord: MagicChord.recommended, status: .taken([raycast]), card: true),
            Shot(name: "card-none-taken", chord: MagicChord.recommended, status: .taken([raycast]), characterOff: true, card: true),
            Shot(name: "card-chord-taken-long-name", chord: MagicChord.recommended, status: .taken([outlook]), card: true),
            Shot(name: "card-none-taken-long-name", chord: MagicChord.recommended, status: .taken([outlook]), characterOff: true, card: true),
            Shot(name: "card-chord-taken-input-source", chord: inputSourceChord, status: .taken([inputSource]), card: true),
            Shot(name: "card-chord-taken-longer-name", chord: MagicChord.recommended, status: .taken([contoso]), card: true),
            Shot(name: "card-none-taken-longer-name", chord: MagicChord.recommended, status: .taken([contoso]), characterOff: true, card: true),
        ]
    }

    private static func stateShots(raycast: MagicChordTaker, notASymbol: String) -> [Shot] {
        [
            Shot(name: "popover-character", chord: nil),
            Shot(name: "popover-chord", chord: MagicChord.recommended),
            Shot(name: "popover-chord-other", chord: optionF5),
            Shot(name: "popover-chord-other-taken", chord: optionF5, takers: [raycast]),
            Shot(name: "popover-none", chord: MagicChord.recommended, characterOff: true),
            Shot(name: "popover-recording-character", chord: nil, stage: .recordingCharacter),
            Shot(name: "popover-recording-chord", chord: MagicChord.recommended, stage: .recording),
            Shot(name: "popover-recording-chord-empty", chord: nil, stage: .recording),
            Shot(name: "popover-character-refused", chord: nil, stage: .characterRefused(notASymbol)),
        ]
    }

    private static func refusedName(_ problem: MagicChordProblem, _ chord: KeyShortcut, _ takers: [MagicChordTaker]) -> String {
        switch problem {
        case .menuShortcut: return takers.isEmpty ? "popover-command-letter" : "popover-refused-no-hint"
        case .optionTypes: return "popover-option-letter"
        default: return "popover-control-letter"
        }
    }

    private static func verdictShot(_ name: String, chord: KeyShortcut, text: String, check: MagicChordCheck, takers: [MagicChordTaker]) -> Shot {
        let verdict = MagicKeyVerdict(chord: chord, text: text, isProblem: true, buttons: MagicKeyFlow.buttons(for: check), opens: nil)
        return Shot(name: name, chord: nil, stage: .verdict(verdict), takers: takers)
    }

    private static func nothingArrived(language: String) -> Shot {
        let unknown = MagicChordTaker(kind: .unknownApp, name: "")
        let verdict = MagicKeyVerdict(chord: nil, text: MagicKeyText.nothingArrived(language: language), isProblem: true,
                                      buttons: MagicKeyFlow.buttons(for: .taken([unknown])), opens: nil)
        return Shot(name: "popover-nothing-arrived", chord: nil, stage: .verdict(verdict))
    }

    private static func turnOffFailed(_ spotlight: MagicChordTaker, language: String) -> Shot {
        let text = ChordInlineText.fitting(spotlight.name, width: MagicKeyLayout.popoverWarningLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
            MagicKeyText.turnOffFailed(chord: commandSpace, names: $0, language: language)
        }
        let verdict = MagicKeyVerdict(chord: commandSpace, text: text, isProblem: true, buttons: [], opens: .keyboardShortcuts, saved: true,
                                      warning: true)
        return Shot(name: "popover-turn-off-failed", chord: commandSpace, stage: .verdict(verdict))
    }

    static func render(_ shot: Shot, to url: URL, appearance: NSAppearance.Name) {
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.config.commandTrigger = "~"
        model.config.magicChord = shot.chord
        model.config.commandTriggerOn = !shot.characterOff
        MagicChordStatus.shared.check = shot.status
        let dialog = MagicKeyDialog(settings: model, chordTakers: FixedChordTakers(answer: shot.takers))
        dialog.stage = shot.stage
        dialog.recommendedTakers = shot.takers
        if shot.card {
            SettingsPageImages.render(Form { MagicKeyCard(model: model) }.formStyle(.grouped), size: cardSize, to: url, appearance: appearance)
        } else {
            let fitting = NSHostingView(rootView: MagicKeyPopover(dialog: dialog)).fittingSize
            SettingsPageImages.render(MagicKeyPopover(dialog: dialog).frame(maxHeight: .infinity, alignment: .top),
                                      size: fitting, to: url, appearance: appearance)
        }
    }
}

private struct FixedChordTakers: MagicChordTakers {
    var answer: [MagicChordTaker]

    func takers(of chord: KeyShortcut) -> [MagicChordTaker] {
        MagicChord.isRecommended(chord) ? answer : []
    }
}
