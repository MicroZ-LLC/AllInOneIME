import AppKit

extension SettingsWindow {
    /// Whether `keyWindow`, a window become key (`NSWindow.didBecomeKeyNotification`'s object), is the settings window
    /// `settings` or a sheet on it: Settings come back to the front, so what `SettingsView` reads again then is read. Any
    /// other window of the process becoming key (the menu bar panel, the start, a dialog of its own) isn't Settings', and
    /// `SettingsView`, kept once the window is closed, reads nothing for it (0.7.8's hang, a defence: the less a window
    /// not shown does, the less can update it at the wrong moment; some of its pages still read on any key window).
    static func concerns(keyWindow: Any?, settings: NSWindow?) -> Bool {
        guard let settings, let window = keyWindow as? NSWindow else { return false }
        return window === settings || window.sheetParent === settings
    }
}

extension SettingsModel {
    /// `keyWindow` became key (`SettingsView`): if it's the settings window or a sheet on it (`SettingsWindow.concerns`),
    /// what may have changed while something else was in front is read again; another window of the process reads nothing.
    func windowBecameKey(_ keyWindow: Any?) {
        guard SettingsWindow.concerns(keyWindow: keyWindow, settings: SettingsWindow.shared.window) else { return }
        refreshJargonInBackground()  // the list may have been edited in the text editor
        readExtensionDigests()  // and an extension source's files, which its suggestions' switch shows
        refreshNotesFolder()  // a volume mounted or unmounted meanwhile
        refreshRecentQuestions()
        // So may the settings, or the input method's menu changed one: read off the main thread (the window becomes key
        // as it opens, too). Back from Terminal after `aws sso login`, say: the AWS profile's line read again.
        reloadIfChangedOffMainForKeyWindow()
    }
}
