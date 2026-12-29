import AppKit

extension SettingsWindow {
    static func concerns(keyWindow: Any?, settings: NSWindow?) -> Bool {
        guard let settings, let window = keyWindow as? NSWindow else { return false }
        return window === settings || window.sheetParent === settings
    }
}

extension SettingsModel {
    func windowBecameKey(_ keyWindow: Any?) {
        guard SettingsWindow.concerns(keyWindow: keyWindow, settings: SettingsWindow.shared.window) else { return }
        refreshJargonInBackground()
        refreshPluginsInBackground()
        readExtensionDigests()
        refreshNotesFolder()
        refreshRecentQuestions()
        reloadIfChangedOffMainForKeyWindow()
    }
}
