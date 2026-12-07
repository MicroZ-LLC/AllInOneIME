import Foundation

extension PanelPresenter {
    /// The footer while dictation records: how to stop (let go of the voice key; hands-free, the pair's tap again:
    /// `ModifierRoles.voiceToggle`), Esc to cancel, and, where a command waits, the action key that stops and runs it once
    /// recognized (`runNowKey`). The voice key as `terms` name it: with its side where it has one ("right Ctrl"), fn alone.
    func listeningFooter(_ composer: Composer) -> String {
        let voice = terms.voiceKey
        let run = composer.draftCommand == nil ? nil : runNowKey(composer)
        if composer.listensHandsFree, let toggle = composer.modifierRoles.voiceToggle {
            let pair = "\(voice) \(terms.name(toggle))"
            guard let run else { return t.tr("再按 \(pair) 结束 · Esc 取消", "Press \(pair) again to stop · Esc cancel") }
            return t.tr("再按 \(pair) 结束 · \(run) 直接执行 · Esc 取消", "Press \(pair) again to stop · \(run) run now · Esc cancel")
        }
        guard terms.voiceKeyHasSide else {  // fn: no side
            guard let run else { return t.tr("松开 \(voice) 结束 · Esc 取消", "Release \(voice) to stop · Esc cancel") }
            return t.tr("松开 \(voice) 结束 · \(run) 直接执行 · Esc 取消", "Release \(voice) to stop · \(run) run now · Esc cancel")
        }
        guard let run else { return t.tr("松开右 \(voice) 结束 · Esc 取消", "Release right \(voice) to stop · Esc cancel") }
        return t.tr("松开右 \(voice) 结束 · \(run) 直接执行 · Esc 取消", "Release right \(voice) to stop · \(run) run now · Esc cancel")
    }

    /// The action key as the footer offers it while dictation records, where pressing it then stops and runs the command
    /// once recognized (`Composer.isActionKey`), nil where it doesn't. Hands-free, with no key held, any action key does.
    /// With the voice key held: ⏎ (no modifier comes with fn; Ctrl+Enter on Windows), and ⌥Space with fn (Space keeps no
    /// fn, so the key is ⌥Space as ever); Space alone is any key, which ends the hold; Windows' Ctrl+Space ("Space", the
    /// right Ctrl already held) where the voice key is the action tap's kind; not a tap of ⌥ (fn is held with it, so it's
    /// none) nor a recorded shortcut (fn may turn its key into another: fn-← is Home).
    private func runNowKey(_ composer: Composer) -> String? {
        let key = composer.actionKey, roles = composer.modifierRoles
        if composer.listensHandsFree { return t.name(key, terms: terms) }
        switch key {
        case .enter: return terms.enter
        case .optionSpace where roles.voiceHold.modifierKind == roles.actionTap: return t.tr("空格", "Space")
        case .optionSpace where roles.voiceHold.modifierKind == nil: return t.name(key, terms: terms)
        case .optionSpace, .optionTap, .space, .shortcut: return nil
        }
    }
}
