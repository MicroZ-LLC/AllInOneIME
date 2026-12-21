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
    }

    static let cardSize = NSSize(width: 720, height: 150)
    static let optionF5 = KeyShortcut(keyCode: 0x60, modifiers: .option, name: "⌥F5")
    static let controlA = KeyShortcut(keyCode: 0x00, modifiers: .control, name: "⌃A")
    static let commandJ = KeyShortcut(keyCode: 0x26, modifiers: .command, name: "⌘J")
    static let optionE = KeyShortcut(keyCode: 0x0E, modifiers: .option, name: "⌥E")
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
        let recommended = MagicChord.recommended
        let hint = MagicChord.suggestion(actionKey: nil, takers: [], current: nil)
        func refused(_ problem: MagicChordProblem, _ chord: KeyShortcut, hint: KeyShortcut?) -> MagicKeyDialog.Stage {
            .verdict(MagicKeyVerdict(chord: chord, text: problem.message(chord, language: language, suggesting: hint), isProblem: true,
                                     buttons: [.tryAnother], opens: nil))
        }
        func taken(_ taker: MagicChordTaker, _ chord: KeyShortcut) -> MagicKeyDialog.Stage {
            .verdict(MagicKeyVerdict(chord: chord, text: taker.reason(chord, modifier: nil, language: language), isProblem: true,
                                     buttons: [.tryAnother, .useAnyway], opens: nil))
        }
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: SymbolicHotkeys.displayName(id: 64, language: language))
        let notASymbol = Config.CommandTriggerProblem.notASymbol.message(typed: "a", language: language)
        return [
            Shot(name: "card-character", chord: nil, card: true),
            Shot(name: "card-chord", chord: recommended, card: true),
            Shot(name: "card-chord-none", chord: recommended, characterOff: true, card: true),
            Shot(name: "card-chord-taken", chord: recommended, status: .taken([raycast]), card: true),
            Shot(name: "card-none-taken", chord: recommended, status: .taken([raycast]), characterOff: true, card: true),
            Shot(name: "popover-character", chord: nil),
            Shot(name: "popover-chord", chord: recommended),
            Shot(name: "popover-chord-other", chord: optionF5),
            Shot(name: "popover-none", chord: recommended, characterOff: true),
            Shot(name: "popover-recording-character", chord: nil, stage: .recordingCharacter),
            Shot(name: "popover-recording-chord", chord: recommended, stage: .recording),
            Shot(name: "popover-character-refused", chord: nil, stage: .characterRefused(notASymbol)),
            Shot(name: "popover-taken", chord: nil, stage: taken(spotlight, commandSpace)),
            Shot(name: "popover-taken-app", chord: nil, stage: taken(raycast, recommended)),
            Shot(name: "popover-command-letter", chord: nil, stage: refused(.menuShortcut, commandJ, hint: hint)),
            Shot(name: "popover-option-letter", chord: nil, stage: refused(.optionTypes, optionE, hint: hint)),
            Shot(name: "popover-control-letter", chord: nil, stage: refused(.editingKey, controlA, hint: hint)),
            Shot(name: "popover-refused-no-hint", chord: nil, stage: refused(.menuShortcut, commandJ, hint: nil)),
        ]
    }

    static func render(_ shot: Shot, to url: URL, appearance: NSAppearance.Name) {
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.config.commandTrigger = "~"
        model.config.magicChord = shot.chord
        model.config.commandTriggerOn = !shot.characterOff
        MagicChordStatus.shared.check = shot.status
        let dialog = MagicKeyDialog(settings: model)
        dialog.stage = shot.stage
        if shot.card {
            SettingsPageImages.render(Form { MagicKeyCard(model: model) }.formStyle(.grouped), size: cardSize, to: url, appearance: appearance)
        } else {
            let fitting = NSHostingView(rootView: MagicKeyPopover(dialog: dialog)).fittingSize
            SettingsPageImages.render(MagicKeyPopover(dialog: dialog).frame(maxHeight: .infinity, alignment: .top),
                                      size: fitting, to: url, appearance: appearance)
        }
    }
}
