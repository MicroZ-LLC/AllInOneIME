import Foundation

extension PanelPresenter {
    /// The footer while dictation records: let go of the voice key to stop, Esc to cancel, and, where a command waits, the
    /// action key pressed while the key is still held stops and runs it (⏎; Space only where the voice key is the action
    /// tap's kind, Windows' Ctrl+Space: ⌘Space and ⌥Space with fn are the system's or say nothing new). The voice key as
    /// `terms` name it: with its side where it has one ("right Ctrl"), fn alone.
    func listeningFooter(_ composer: Composer) -> String {
        let key = composer.actionKey, voice = terms.voiceKey, enter = terms.enter, roles = composer.modifierRoles
        let spaceRuns = roles.voiceHold.modifierKind == roles.actionTap
        let runsNow = composer.draftCommand != nil && (key == .optionSpace && spaceRuns || key == .enter)
        guard terms.voiceKeyHasSide else {  // fn: no side, and not the action tap's kind
            return runsNow ? t.tr("松开 \(voice) 结束 · \(enter) 直接执行 · Esc 取消", "Release \(voice) to stop · \(enter) run now · Esc cancel")
                : t.tr("松开 \(voice) 结束 · Esc 取消", "Release \(voice) to stop · Esc cancel")
        }
        guard runsNow else { return t.tr("松开右 \(voice) 结束 · Esc 取消", "Release right \(voice) to stop · Esc cancel") }
        return key == .enter ? t.tr("松开右 \(voice) 结束 · \(enter) 直接执行 · Esc 取消", "Release right \(voice) to stop · \(enter) run now · Esc cancel")
            : t.tr("松开右 \(voice) 结束 · 空格 直接执行 · Esc 取消", "Release right \(voice) to stop · Space run now · Esc cancel")
    }
}
