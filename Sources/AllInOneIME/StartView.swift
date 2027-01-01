import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct StartView: View {
    static let size = windowSize(itemByItem: AccessibilityPane.opensItemByItem)

    static func windowSize(itemByItem: Bool) -> NSSize { NSSize(width: 560, height: itemByItem ? 530 : 440) }

    @ObservedObject var model: StartModel
    @ObservedObject var settings: SettingsModel
    var itemByItem = AccessibilityPane.opensItemByItem
    var height: CGFloat? = StartView.size.height
    @ObservedObject private var chinese = ChineseStart.shared
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    private var chord: KeyShortcut? { settings.config.magicChord }
    private var prefix: String { settings.config.commandPrefix }
    private var magicKey: String { chord.map { MagicChord.name($0, language: UIText.language) } ?? prefix }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if let choices = chinese.question {
                StartChineseQuestion(choices: choices, choose: { chinese.choose($0, in: settings) }, noChinese: chinese.noChinese)
            } else {
                steps
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 24)
        .frame(width: Self.size.width, height: height, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder private var steps: some View {
        switch model.step {
        case 1: switchStep
        case 2: permissionsStep
        case 3: connectStep
        default: tryStep
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            Text("AllInOneIME").font(.system(size: 15, weight: .semibold))
            Spacer()
            if chinese.question == nil { stepsLeft }
        }
    }

    @ViewBuilder private var stepsLeft: some View {
        HStack(spacing: 6) {
            ForEach(1...StartModel.stepCount, id: \.self) { index in
                Circle().fill(index == model.step ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
            }
        }
        .accessibilityHidden(true)
        Text("\(model.step) / \(StartModel.stepCount)").font(.callout).foregroundStyle(.secondary).monospacedDigit()
    }

    private func title(_ text: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 22, weight: .semibold))
            Text(body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    static let keyboardSettings = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")

    private var switchStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.sourceAdded {
                title(tr("先切到 AllInOneIME", "Switch to AllInOneIME"),
                      tr("点「现在切换」，或在菜单栏的输入法菜单里选 AllInOneIME。之后按 Control + 空格，会在最近用的两个输入法之间来回切。",
                         "Click Switch Now, or choose AllInOneIME in the Input menu in the menu bar. After that, Control + Space goes between the two input sources you used last."))
                Button(tr("现在切换", "Switch Now")) { StartWindow.switchToOurs(for: model) }
                    .controlSize(.large).keyboardShortcut(.defaultAction)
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
            ChineseStartLineView(settings: settings)
            HStack {
                Button(tr("跳过上手", "Skip")) { StartWindow.close() }.buttonStyle(.link)
                Spacer()
            }
        }
    }

    private var addStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            title(tr("先添加 AllInOneIME", "Add AllInOneIME first"),
                  tr("在「键盘」设置的「输入法」里点「编辑…」，再点左下角的 +，选「英语」下的 AllInOneIME，点「添加」。加好以后，这里自己往下走。",
                     "In Keyboard settings, under Input Sources, click Edit…, then + at the bottom left, choose AllInOneIME under English and click Add. Once you have, this goes on by itself."))
            Button(InputSourceStatus.button) {
                if let url = Self.keyboardSettings { NSWorkspace.shared.openWithoutWaiting(url) }
            }
            .controlSize(.large).keyboardShortcut(.defaultAction)
            Text(InputSourceStatus.steps).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .task {
            while !Task.isCancelled, !model.sourceAdded {
                try? await Task.sleep(for: .seconds(StartPermissions.pollInterval))
                if !Task.isCancelled { StartWindow.lookForOurs(model) }
            }
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title(tr("权限", "Permissions"),
                  tr("AllInOneIME 需要 macOS 允许下面这些。允许了的会打上勾。", "AllInOneIME needs macOS to allow these. Each one allowed shows a checkmark."))
            StartPermissionsCard(itemByItem: itemByItem)
            Spacer(minLength: 0)
            ChineseStartLineView(settings: settings)
            HStack {
                Button(tr("跳过上手", "Skip")) { StartWindow.close() }.buttonStyle(.link)
                Spacer()
                Button(tr("继续", "Continue")) {
                    AccessibilityStepsPanel.close()
                    model.permissionsDone()
                }
                    .controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
    }

    private var connectStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title(tr("接上 AI", "Connect an AI"),
                  tr("登录后每天免费 200 次，不用自己的 AWS 或 API Key。", "Sign in for 200 free requests a day, with no AWS or API key of your own."))
            HStack(spacing: 10) {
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
            Text(tr("已经有自己的 AI？", "Already have your own AI?")).font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            ownAI(tr("使用我自己的 AI…", "Use My Own AI…"))
            Spacer(minLength: 0)
            ChineseStartLineView(settings: settings)
            HStack {
                Spacer()
                Button(tr("稍后再说", "Later")) { model.later() }
            }
        }
    }

    private func ownAI(_ name: String) -> some View {
        Button(name) {
            settings.reloadIfChangedOffMain {
                SettingsWindow.shared.show(page: .ai, spot: .provider, card: AIChoice.all.first { $0 != settings.config.ai })
            }
        }
    }

    private var tryStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title(tr("\(magicKey) 后面，想说什么就打什么", "After \(magicKey), type what you want"),
                  tr("不用记命令。打完它会列出能帮你做的事，↑↓ 选一个，回车执行。在下面试一次。",
                     "No commands to remember. Once you've typed, it lists what it can do; ↑↓ choose one, Return does it. Try it below."))
            TextField("", text: $text)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($fieldFocused)
                .accessibilityLabel(tr("试一试", "Try it"))
            HStack(spacing: 8) {
                ForEach(StartModel.examples, id: \.self) { example in
                    Button(prefix + example) { type(example) }
                }
            }
            if !model.keysAllowed {
                Text(tr("没有「辅助功能」权限，AllInOneIME 没法替你在这里打字：例子只会填进框里，不会列出能做的事。可以自己打 \(magicKey) 和想说的话，或者在 系统设置 → 隐私与安全性 → 辅助功能 里允许 AllInOneIME。",
                        "Without Accessibility, AllInOneIME can't type here for you: an example is only put in the field, and no list opens. Type \(magicKey) and your text yourself, or allow AllInOneIME in System Settings → Privacy & Security → Accessibility."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !model.keysAllowed, let renamed = AccessibilityPane.renamed(itemByItem: itemByItem) {
                Text(renamed).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ChineseStartLineView(settings: settings)
            HStack {
                Spacer()
                Button(tr("完成", "Done")) { StartWindow.close() }
            }
        }
        .onAppear {
            DispatchQueue.main.async { type(nil) }
        }
        .onChange(of: model.triggerAsks) { type(nil) }
    }

    private func type(_ example: String?, attempt: Int = 0, asked: Int? = nil) {
        if example == nil, model.triggerTyped { return }
        let asked = asked ?? StartWindow.askKeys()
        let field = StartModel.tryField(trigger: prefix, example: example)
        let strokes = StartModel.strokes(for: field.typed, cancelFirst: StartModel.shouldCancelFirst(example: example), chord: chord)
        fieldFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0 : 0.1)) {
            guard asked == StartWindow.keysAsked else { return }
            let editor = StartWindow.isKey ? NSApp.keyWindow?.firstResponder as? NSTextView : nil
            switch StartModel.tryInput(example: example, step: model.step, windowIsKey: editor != nil,
                                       typed: model.triggerTyped, trusted: AXIsProcessTrusted()) {
            case .text?:
                model.triggerWasTyped()
                put(field.typed, in: editor)
            case .keys?:
                guard let editor else { return }
                guard StartKeys.field() != nil else {
                    if StartKeys.mayComeYet, attempt < 20 { return type(example, attempt: attempt + 1, asked: asked) }
                    model.triggerWasTyped()
                    return put(field.typed, in: editor)
                }
                model.triggerWasTyped()
                typeKeys(strokes, into: editor, preset: field.preset, asked: asked)
            case nil:
                if editor == nil, attempt < 20 { type(example, attempt: attempt + 1, asked: asked) }
            }
        }
    }

    private func typeKeys(_ strokes: [StartModel.Stroke], into editor: NSTextView, preset: String, asked: Int) {
        let cancel = Array(strokes.prefix { $0 == .escape })
        let keys = Array(strokes.dropFirst(cancel.count))
        guard !cancel.isEmpty, Self.draftOpen() else {
            empty(editor, preset: preset, then: keys, asked: asked)
            return
        }
        StartFieldSettle.watch(editor, draftOpen: Self.draftOpen) {
            guard asked == StartWindow.keysAsked, StartWindow.isKey, NSApp.keyWindow?.firstResponder === editor else { return }
            empty(editor, preset: preset, then: keys, asked: asked)
        }
        Self.post(cancel, into: editor, asked: asked)
    }

    private func put(_ text: String, in editor: NSTextView?) {
        if editor != nil, Self.draftOpen() { AllInOneIMEInputController.activeController?.cancelComposition() }
        self.text = text
        guard let editor else { return }
        editor.inputContext?.discardMarkedText()
        editor.string = text
        editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
    }

    @MainActor
    private static func draftOpen() -> Bool {
        let controller = AllInOneIMEInputController.activeController
        return CandidatePanel.shared.isShowing || controller?.composer.isComposing == true || controller?.isTypingOut == true
    }

    private func empty(_ editor: NSTextView, preset: String, then keys: [StartModel.Stroke], asked: Int) {
        editor.inputContext?.discardMarkedText()
        text = preset
        editor.string = preset
        Self.post(keys, into: editor, asked: asked)
    }

    private static let modifierFlags: [(Modifiers, CGEventFlags)] = [
        (.shift, .maskShift), (.control, .maskControl), (.option, .maskAlternate), (.command, .maskCommand),
    ]

    private static func post(_ strokes: [StartModel.Stroke], into editor: NSTextView, asked: Int) {
        guard let stroke = strokes.first, asked == StartWindow.keysAsked, StartWindow.isKey else { return }
        let units = Array(stroke.characters.utf16)
        if let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: stroke.keyCode, keyDown: true) {
            event.flags = CGEventFlags(modifierFlags.filter { stroke.held.contains($0.0) || $0.0 == .shift && stroke.shift }.map(\.1))
            if !units.isEmpty { event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units) }
            StartKeys.give(event, to: StartKeys.field()) { editor.insertText($0, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }
        DispatchQueue.main.async { post(Array(strokes.dropFirst()), into: editor, asked: asked) }
    }
}
