import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
enum MagicKeyImages {
    static func run(output: URL, chinese: Bool, dark: Bool) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        MagicChordStatus.shared.frozen = true
        let appearance: NSAppearance.Name = dark ? .darkAqua : .aqua
        let suffix = (dark ? "-dark" : "-light") + (chinese ? "-zh" : "")
        let language = UIText.language
        let raycast = MagicChordTaker(kind: .app(bundleID: LauncherHotkeys.raycastID), name: "Raycast")
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: SymbolicHotkeys.displayName(id: 64, language: language))
        let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")

        func shoot(_ name: String, size: NSSize, chord: KeyShortcut?, status: MagicChordCheck? = nil,
                   stage: MagicKeyDialog.Stage = .idle, card: Bool) {
            let model = SettingsModel(configURL: Config.defaultURL, persists: false)
            model.config.commandTrigger = "~"
            model.config.magicChord = chord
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
        shoot("card-character", size: cardSize, chord: nil, card: true)
        shoot("card-chord", size: cardSize, chord: MagicChord.recommended, card: true)
        shoot("card-chord-taken", size: NSSize(width: 720, height: 190), chord: MagicChord.recommended,
              status: .taken([raycast]), card: true)
        shoot("popover-character", size: popoverSize, chord: nil, card: false)
        shoot("popover-chord", size: popoverSize, chord: MagicChord.recommended, card: false)
        let reason = spotlight.reason(commandSpace, modifier: nil, language: language)
        let verdict = MagicKeyVerdict(chord: commandSpace, text: reason, isProblem: true, buttons: [.tryAnother, .useAnyway], opens: nil)
        shoot("popover-taken", size: NSSize(width: 420, height: 380), chord: nil, stage: .verdict(verdict), card: false)
        exit(0)
    }
}
