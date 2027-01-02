import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func otherCommands(than original: String?) -> [CustomCommand] { store.otherCommands(than: original) }

    @discardableResult
    func saveCommand(_ command: CustomCommand, editing original: String?, shown: CustomCommand? = nil) -> Bool {
        guard store.saveCommand(command, editing: original, shown: shown) else { return false }
        commandSourceChanged(saved: command, was: shown)
        return true
    }

    func deleteCommand(named name: String, shown: CustomCommand? = nil) {
        store.deleteCommand(named: name, shown: shown)
        commandSourceChanged(saved: nil, was: shown)
    }

    func deleteRefusedCommand(_ refused: CustomCommand.Refused) { store.deleteRefusedCommand(refused) }

    func allowCommand(_ command: CustomCommand) {
        store.allowCommand(command)
        commandSourceChanged(saved: command, was: command)
    }
}
