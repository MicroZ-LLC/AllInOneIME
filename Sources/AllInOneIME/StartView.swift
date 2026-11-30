import AllInOneIMECore
import SwiftUI

/// The start's steps (#122; four since 0.7.7's Permissions), 560 × 440: the app's icon and name, the step's dots and
/// "1 / 4" (`StartModel.stepCount`), then the step.
struct StartView: View {
    @ObservedObject var model: StartModel
    /// Step 3's sign-in, through Settings → AI's own calls (`SettingsModel.signIn`).
    @ObservedObject var settings: SettingsModel
    /// Step 4's field.
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    private var trigger: String { settings.config.commandTrigger }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            switch model.step {
            case 1: switchStep
            case 2: permissionsStep
            case 3: connectStep
            default: tryStep
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 24)
        .frame(width: 560, height: 440, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            Text("AllInOneIME").font(.system(size: 15, weight: .semibold))
            Spacer()
            HStack(spacing: 6) {
                ForEach(1...StartModel.stepCount, id: \.self) { index in
                    Circle().fill(index == model.step ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            Text("\(model.step) / \(StartModel.stepCount)").font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func title(_ text: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 22, weight: .semibold))
            Text(body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 1. Switch to AllInOneIME

    /// System Settings → Keyboard, where step 1 sends the user to add the input source.
    static let keyboardSettings = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")

    private var switchStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.sourceAdded {
                title(tr("先切到 AllInOneIME", "Switch to AllInOneIME"),
                      tr("按 Control + 空格，或在菜单栏的输入法菜单里选 AllInOneIME。切过去以后，这里自己往下走。",
                         "Press Control + Space, or choose AllInOneIME in the Input menu in the menu bar. Once you have, this goes on by itself."))
                HStack(spacing: 8) {
                    Image(systemName: "keyboard").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(tr("现在的输入法：", "Input source now: ")).foregroundStyle(.secondary)
                    Text(model.sourceName.isEmpty ? "—" : model.sourceName).fontWeight(.medium)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
            } else {
                addStep
            }
            Spacer(minLength: 0)
            HStack {
                Button(tr("跳过上手", "Skip")) { StartWindow.close() }.buttonStyle(.link)
                Spacer()
            }
        }
    }

    /// Step 1 while the input source isn't added (a fresh install where macOS left that to the user): where to add it,
    /// and the button to Keyboard settings; once it is added, step 1 says to switch to it.
    private var addStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            title(tr("先添加 AllInOneIME", "Add AllInOneIME first"),
                  tr("在「键盘」设置的「输入法」里点「编辑…」，再点左下角的 +，选「英语」下的 AllInOneIME，点「添加」。加好以后，这里自己往下走。",
                     "In Keyboard settings, under Input Sources, click Edit…, then + at the bottom left, choose AllInOneIME under English and click Add. Once you have, this goes on by itself."))
            Button(InputSourceStatus.button) {
                if let url = Self.keyboardSettings { NSWorkspace.shared.open(url) }
            }
            .controlSize(.large).keyboardShortcut(.defaultAction)
            Text(InputSourceStatus.steps).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 2. Permissions

    /// What AllInOneIME asks of macOS (`StartPermission`), each with its live status and button, one card. It never goes
    /// on by itself (notifications are optional, and the user reads what is allowed): Continue does.
    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title(tr("权限", "Permissions"),
                  tr("AllInOneIME 需要 macOS 允许下面这些。允许了的会打上勾。", "AllInOneIME needs macOS to allow these. Each one allowed shows a checkmark."))
            StartPermissionsCard()
            Spacer(minLength: 0)
            HStack {
                Button(tr("跳过上手", "Skip")) { StartWindow.close() }.buttonStyle(.link)
                Spacer()
                Button(tr("继续", "Continue")) { model.permissionsDone() }
                    .controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: 3. Connect an AI

    private var connectStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title(tr("接上 AI", "Connect an AI"),
                  tr("登录后每天免费 200 次，不用自己的 AWS 或 API Key。", "Sign in for 200 free requests a day, with no AWS or API key of your own."))
            HStack(spacing: 10) {
                // Google's sign-in only where the service offers it, as Settings → AI shows it; Email works everywhere, so
                // it is the default button.
                if HostedService.googleEnabled {
                    Button(tr("用 Google 登录", "Sign in with Google")) { settings.signIn(.google) }
                        .controlSize(.large)
                }
                Button(tr("用邮箱登录 / 注册", "Sign in / Sign up with Email")) { settings.signIn(.email) }
                    .controlSize(.large).keyboardShortcut(.defaultAction)
                if settings.accountBusy { ProgressView().controlSize(.small) }
            }
            .disabled(settings.accountBusy)
            if let error = settings.accountError {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            // A CLI with a subscription, an API key, a cloud service or Apple's model: each is chosen in Settings → AI,
            // and this goes on by itself once the one chosen is ready (`StartModel.aiReady`).
            Text(tr("已经有自己的 AI？", "Already have your own AI?")).font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            ownAI(tr("使用我自己的 AI…", "Use My Own AI…"))
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button(tr("稍后再说", "Later")) { model.later() }
            }
        }
    }

    /// "Already have your own AI?": Settings → AI, where each is chosen, pointed at the first card (`AIChoice.all`'s) that
    /// isn't the AI in use, so that the choices open from the top whatever is in use (#174: pointed at the one in use,
    /// the page stays collapsed). The config file read first (off the main thread), as Settings compares the card with
    /// it.
    private func ownAI(_ name: String) -> some View {
        Button(name) {
            settings.reloadIfChangedOffMain {
                SettingsWindow.shared.show(page: .ai, spot: .provider, card: AIChoice.all.first { $0 != settings.config.ai })
            }
        }
    }

    // MARK: 4. Try one @

    private var tryStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title(tr("\(trigger) 后面，想说什么就打什么", "After \(trigger), type what you want"),
                  tr("不用记命令。打完它会列出能帮你做的事，↑↓ 选一个，回车执行。在下面试一次。",
                     "No commands to remember. Once you've typed, it lists what it can do; ↑↓ choose one, Return does it. Try it below."))
            TextField("", text: $text)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($fieldFocused)
                .accessibilityLabel(tr("试一试", "Try it"))
            HStack(spacing: 8) {
                ForEach(StartModel.examples, id: \.self) { example in
                    Button(trigger + example) { type(example) }
                }
            }
            if !model.keysAllowed {
                Text(tr("没有「辅助功能」权限，AllInOneIME 没法替你在这里打字：例子只会填进框里，不会列出能做的事。可以自己打 \(trigger) 和想说的话，或者在 系统设置 → 隐私与安全性 → 辅助功能 里允许 AllInOneIME。",
                        "Without Accessibility, AllInOneIME can't type here for you: an example is only put in the field, and no list opens. Type \(trigger) and your text yourself, or allow AllInOneIME in System Settings → Privacy & Security → Accessibility."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                // Only a click (#198): Return in the field is the @ list's, and with no list open it does nothing.
                Button(tr("完成", "Done")) { StartWindow.close() }
            }
        }
        .onAppear {
            DispatchQueue.main.async { type(nil) }
        }
        // The window became key with the field still to have its magic key (the step came up behind Settings).
        .onChange(of: model.triggerAsks) { type(nil) }
    }

    /// The magic key, then the example if any, typed into step 4's field as real key events, posted to the session as
    /// the keyboard's are (#198): an event fed to the field's input context never reaches the input method, so only these
    /// open the @ list. The field emptied first (anything typed there before, and what was being typed, dropped), the
    /// focus in it; nothing posted unless the start's window is the key window, as the keys go wherever the focus is.
    /// An example's keys begin with two Escapes (`StartModel.shouldCancelFirst`), which end what the @ list has open:
    /// emptying the field alone leaves the input method's draft open, and the example would go onto it. The field is
    /// emptied once what the Escapes put in has come back (`StartFieldSettle`), right before the rest is typed.
    /// Each call is a new ask (`StartWindow.askKeys`): an older one's tries and wait still to come do nothing.
    /// The magic key alone goes in once (`StartModel.tryInput`): asked for again after the field has had it (the window
    /// becoming key again), nothing is done, so that an example's keys still to come aren't dropped. Without
    /// Accessibility (`AXIsProcessTrusted`) nothing is posted, as macOS drops the keys, and the field isn't emptied for
    /// them: the text is put in it (`put`).
    private func type(_ example: String?, attempt: Int = 0, asked: Int? = nil) {
        if example == nil, model.triggerTyped { return }
        let asked = asked ?? StartWindow.askKeys()
        let field = StartModel.tryField(trigger: trigger, example: example)
        let strokes = StartModel.strokes(for: field.typed, cancelFirst: StartModel.shouldCancelFirst(example: example))
        fieldFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0 : 0.1)) {
            guard asked == StartWindow.keysAsked else { return }  // a newer ask, or the window closed
            let editor = StartWindow.isKey ? NSApp.keyWindow?.firstResponder as? NSTextView : nil
            switch StartModel.tryInput(example: example, step: model.step, windowIsKey: editor != nil,
                                       typed: model.triggerTyped, trusted: AXIsProcessTrusted()) {
            case .text?:
                model.triggerWasTyped()
                put(field.typed, in: editor)
            case .keys?:
                guard let editor else { return }
                model.triggerWasTyped()
                typeKeys(strokes, into: editor, preset: field.preset, asked: asked)
            case nil:
                // The window may not be key yet as the step comes up: asked again for up to two seconds, then as it
                // becomes key (`StartModel.windowBecameKey`).
                if editor == nil, attempt < 20 { type(example, attempt: attempt + 1, asked: asked) }
            }
        }
    }

    /// `strokes` posted into the field `editor` has: an example's Escapes first, then, once they are handled, the field
    /// emptied and the rest typed (above).
    private func typeKeys(_ strokes: [StartModel.Stroke], into editor: NSTextView, preset: String, asked: Int) {
        let cancel = Array(strokes.prefix { $0 == .escape })
        let keys = Array(strokes.dropFirst(cancel.count))
        guard !cancel.isEmpty else {
            empty(editor, preset: preset, then: keys)
            return
        }
        StartFieldSettle.watch(editor, draftOpen: Self.draftOpen) {
            // The focus may have left the field (or the window gone) while the Escapes were handled.
            guard asked == StartWindow.keysAsked, StartWindow.isKey, NSApp.keyWindow?.firstResponder === editor else { return }
            empty(editor, preset: preset, then: keys)
        }
        Self.post(cancel)
    }

    /// Without Accessibility: `text` put into the field itself, the caret after it, in place of what it had. With the
    /// field focused (`editor`), what the input method has open there (a draft typed by hand, its panel) ends first, as an
    /// example's Escapes end it otherwise: the field never shows a draft, and the next key would go on with it.
    private func put(_ text: String, in editor: NSTextView?) {
        if editor != nil, Self.draftOpen() { AllInOneIMEInputController.activeController?.cancelComposition() }
        self.text = text
        guard let editor else { return }
        editor.inputContext?.discardMarkedText()
        editor.string = text
        editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
    }

    /// Whether the input method (this process's) has what an Escape ends open: a draft, a panel, a result being typed
    /// out. The field never shows a draft (nothing of it is marked there), so it is asked here.
    @MainActor
    private static func draftOpen() -> Bool {
        let controller = AllInOneIMEInputController.activeController
        return CandidatePanel.shared.isShowing || controller?.composer.isComposing == true || controller?.isTypingOut == true
    }

    /// The field emptied, marked text and all, then `keys` typed into it.
    private func empty(_ editor: NSTextView, preset: String, then keys: [StartModel.Stroke]) {
        editor.inputContext?.discardMarkedText()
        text = preset
        editor.string = preset
        Self.post(keys)
    }

    /// Each stroke down and up, as from the keyboard: its key (US layout) with Shift where it takes it, and its character
    /// set as the event's characters whatever its key, so another layout types the same text (the input method reads the
    /// text from the characters). Not marked as ours (`PostedKeys`), so the input method takes them.
    private static func post(_ strokes: [StartModel.Stroke]) {
        let source = CGEventSource(stateID: .privateState)
        for stroke in strokes {
            let units = Array(stroke.characters.utf16)
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: down) else { continue }
                event.flags = stroke.shift ? .maskShift : []
                // Escape has none of its own: it keeps the key's, as a real Escape does.
                if !units.isEmpty { event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units) }
                event.post(tap: .cgSessionEventTap)
            }
        }
    }
}
