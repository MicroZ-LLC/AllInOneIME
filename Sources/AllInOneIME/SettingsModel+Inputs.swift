import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func setUILanguage(_ language: String?) {
        store.setUILanguage(language)
        SettingsWindow.shared.updateTitle()
    }

    func setMenuBarIcon(_ on: Bool) {
        store.setMenuBarIcon(on)
        if persists { applyMenuBarIcon(on) }
    }
    func applyRime() { fuzzyBlocked = applyRimePatch(config.fuzzyPinyin, config.typedChinese, config.typedPinyin, config.typedShapeCode) == .userFile }
    static let fuzzyDefaults = SettingsStore.fuzzyDefaults

    func setFuzzyPinyin(_ ids: [String]) {
        store.setFuzzyPinyin(ids)
        guard persists else { return }
        applyRime()
    }

    func setChineseCharacters(_ characters: ChineseCharacters) {
        guard characters != config.chineseCharacters else { return }
        store.setChineseCharacters(characters)
        guard persists else { return }
        applyRime()
    }

    func setPinyinScheme(_ scheme: PinyinScheme) {
        guard scheme != config.typedPinyin else { return }
        store.setPinyinScheme(scheme)
        guard persists else { return }
        applyRime()
    }
}
