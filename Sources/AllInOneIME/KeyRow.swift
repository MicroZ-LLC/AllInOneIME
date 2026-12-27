import AllInOneIMECore
import AppKit
import SwiftUI

extension KeyState {
    func label(missing: String) -> Text {
        switch self {
        case .saved, .shell:
            return Text("✓").foregroundColor(.doneText) + Text(text(missing: missing).dropFirst()).foregroundColor(.primary)
        case .missing:
            return Text(missing).foregroundColor(.warningText)
        case .loading:
            return Text("")
        }
    }
}

struct KeyRowContent: View {
    let state: KeyState
    let missing: String
    let prompt: String
    let removeTitle: (_ everywhere: Bool) -> String
    var removeMessage: String? = nil
    var formFieldWidth: CGFloat? = nil
    let save: (String) -> Void
    let remove: (() -> Void)?
    @Binding var editing: Bool
    @State private var text = ""
    @State private var removing = false
    @FocusState private var focused: Bool

    private var blank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Group {
            if state == .missing || editing {
                VStack(alignment: formFieldWidth == nil ? .trailing : .leading, spacing: 4) {
                    HStack {
                        SecureField("", text: $text, prompt: formFieldWidth == nil ? Text(prompt) : nil)
                            .labelsHidden()
                            .quietPrompt(prompt, shown: formFieldWidth != nil && text.isEmpty, inset: 8)
                            .accessibilityLabel(prompt)
                            .frame(maxWidth: formFieldWidth)
                            .focused($focused)
                            .onSubmit(commit)
                            .onExitCommand(perform: cancel)
                        Button(tr("保存", "Save"), action: commit).disabled(blank)
                        if state != .missing { Button(tr("取消", "Cancel"), action: cancel) }
                    }
                    if state == .missing { state.label(missing: missing).font(formFieldWidth == nil ? .callout : .caption) }
                }
            } else {
                HStack(spacing: 8) {
                    state.label(missing: missing)
                    Spacer(minLength: 8)
                    if state.isSet {
                        Button(tr("替换…", "Replace…")) { editing = true }
                        if let remove {
                            Button(tr("移除…", "Remove…", key: "keyRow.delete")) { removing = true }
                                .alert(removeQuestion, isPresented: $removing) {
                                    Button(tr("取消", "Cancel"), role: .cancel) {}.keyboardShortcut(.defaultAction)
                                    Button(tr("移除", "Remove", key: "remove.delete"), role: .destructive, action: remove)
                                } message: {
                                    if let message = removeDetail { Text(message) }
                                }
                        }
                    }
                }
            }
        }
        .onAppear { if editing { focused = true } }
        .onChange(of: editing) { if editing { focused = true } else { text = "" } }
    }

    private var removeQuestion: String { removeTitle(removesEverywhere) }

    private var removesEverywhere: Bool { ICloudSyncController.shared.keys?.syncing == true }

    private var removeDetail: String? {
        let parts = [removeMessage, removesEverywhere ? Self.unreachedMacs : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    static var unreachedMacs: String {
        tr(
            "关了「API 密钥和密码」的 Mac，或还在用 0.6.4 的 Mac，会留着自己的那份；那台 Mac 以后打开密钥同步时，会把它放回来。",
            "A Mac with “API keys and passwords” off, or one still on 0.6.4, keeps its own copy, and puts it back if it turns key sync on later."
        )
    }

    private func commit() {
        guard !blank else { return }
        save(text)
        text = ""
        editing = false
    }

    private func cancel() {
        text = ""
        editing = false
    }
}

struct KeySheet: View {
    @ObservedObject var model: SettingsModel
    let provider: Provider
    let close: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    private var blank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var name: String { UIText.name(provider) }

    static func shortName(_ provider: Provider) -> String {
        switch provider {
        case .anthropic: return "Claude"
        case .gemini: return "Gemini"
        default: return UIText.name(provider)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("\(name) 的 key", "\(name) key")).font(.headline)
            model.keyState(provider).label(missing: tr("还没有 API key", "No API key yet")).font(.callout)
            SecureField("", text: $text, prompt: Text(tr("粘贴 API key", "Paste the API key")))
                .labelsHidden()
                .focused($focused)
                .onSubmit(save)
            Text(tr("key 存在钥匙串里，不会发给 AI。", "Keys are kept in your keychain and never sent to the AI."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(tr("保存并使用 \(Self.shortName(provider))", "Save and Use \(Self.shortName(provider))"), action: saveAndUse)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(blank)
                Spacer()
                Button(tr("取消", "Cancel"), role: .cancel, action: close).keyboardShortcut(.cancelAction)
                Button(tr("保存", "Save"), action: save).keyboardShortcut(.defaultAction).disabled(blank)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { focused = true }
    }

    private func save() {
        guard !blank else { return }
        model.saveKey(text, for: provider)
        text = ""
        close()
    }

    private func saveAndUse() {
        guard !blank else { return }
        model.saveKeyAndUse(text, for: provider)
        text = ""
        close()
    }
}

struct KeySheetRequest: Identifiable, Equatable {
    let provider: Provider
    var id: String { provider.rawValue }
}
