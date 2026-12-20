import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
enum MagicKeyImages {
    static func run(output: URL, chinese: Bool, dark: Bool, language chosen: String? = nil) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chosen ?? (chinese ? "zh" : "en")
        MagicChordStatus.shared.frozen = true
        let appearance: NSAppearance.Name = dark ? .darkAqua : .aqua
        let suffix = (dark ? "-dark" : "-light") + (chinese ? "-zh" : "") + (chosen.map { "-" + $0 } ?? "")
        let language = UIText.language
        let raycast = MagicChordTaker(kind: .app(bundleID: LauncherHotkeys.raycastID), name: "Raycast")
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: SymbolicHotkeys.displayName(id: 64, language: language))
        let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")

        func shoot(_ name: String, size: NSSize, chord: KeyShortcut?, status: MagicChordCheck? = nil,
                   stage: MagicKeyDialog.Stage = .idle, characterOff: Bool = false, card: Bool) {
            let model = SettingsModel(configURL: Config.defaultURL, persists: false)
            model.config.commandTrigger = "~"
            model.config.magicChord = chord
            model.config.commandTriggerOn = !characterOff
            MagicChordStatus.shared.check = status
            let dialog = MagicKeyDialog(settings: model)
            dialog.stage = stage
            let url = output.appendingPathComponent("built-\(name)\(suffix).png")
            if card {
                SettingsPageImages.render(Form { MagicKeyCard(model: model) }.formStyle(.grouped), size: size, to: url, appearance: appearance)
            } else {
                SettingsPageImages.render(MagicKeyPopover(dialog: dialog).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top),
                                     size: size, to: url, appearance: appearance)
            }
        }

        let cardSize = NSSize(width: 720, height: 150), popoverSize = NSSize(width: 420, height: 330)
        let commandLetter = KeyShortcut(keyCode: 0x26, modifiers: .command, name: "⌘J")
        let optionLetter = KeyShortcut(keyCode: 0x0E, modifiers: .option, name: "⌥E")
        let reason = spotlight.reason(commandSpace, modifier: nil, language: language)
        let taken = MagicKeyVerdict(chord: commandSpace, text: reason, isProblem: true, buttons: [.tryAnother, .useAnyway], opens: nil)
        let letterText = MagicChordProblem.menuShortcut.message(commandLetter, language: language)
        let refused = MagicKeyVerdict(chord: commandLetter, text: letterText, isProblem: true, buttons: [.tryAnother], opens: nil)
        let optionText = MagicChordProblem.optionTypes.message(optionLetter, language: language)
        let optionRefused = MagicKeyVerdict(chord: optionLetter, text: optionText, isProblem: true, buttons: [.tryAnother], opens: nil)
        let notASymbol = Config.CommandTriggerProblem.notASymbol.message(language: language)
        shoot("card-character", size: cardSize, chord: nil, card: true)
        shoot("card-chord", size: cardSize, chord: MagicChord.recommended, card: true)
        shoot("card-chord-taken", size: NSSize(width: 720, height: 190), chord: MagicChord.recommended,
              status: .taken([raycast]), card: true)
        shoot("card-none-taken", size: NSSize(width: 720, height: 190), chord: MagicChord.recommended,
              status: .taken([raycast]), characterOff: true, card: true)
        shoot("popover-character", size: popoverSize, chord: nil, card: false)
        shoot("popover-chord", size: popoverSize, chord: MagicChord.recommended, card: false)
        shoot("popover-none", size: popoverSize, chord: MagicChord.recommended, characterOff: true, card: false)
        shoot("popover-recording-character", size: popoverSize, chord: nil, stage: .recordingCharacter, card: false)
        shoot("popover-character-refused", size: NSSize(width: 420, height: 420), chord: nil,
              stage: .characterRefused(notASymbol), card: false)
        shoot("popover-taken", size: NSSize(width: 420, height: 380), chord: nil, stage: .verdict(taken), card: false)
        shoot("popover-command-letter", size: NSSize(width: 420, height: 380), chord: nil, stage: .verdict(refused), card: false)
        shoot("popover-option-letter", size: NSSize(width: 420, height: 380), chord: nil,
              stage: .verdict(optionRefused), card: false)
        exit(0)
    }
}
