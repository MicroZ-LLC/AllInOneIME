import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct StartGameView: View {
    @ObservedObject var model: StartModel
    @ObservedObject var settings: SettingsModel
    @State private var text = ""
    @State private var said = StartGame.Said.nothing
    @State private var demo: Task<Void, Never>?
    @FocusState private var fieldFocused: Bool

    private var chord: KeyShortcut? { settings.config.magicChord }
    private var prefix: String { settings.config.commandPrefix }
    private var magicKey: String { chord.map { MagicChord.name($0, language: UIText.language) } ?? prefix }
    private var passed: Bool { model.game?.levelPassed ?? false }

    var body: some View {
        if let game = model.game, let level = game.level {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(level.title).font(.system(size: 22, weight: .semibold))
                    Spacer()
                    progress(game)
                }
                bubble(level.friendAsks)
                Text(level.hint(magicKey)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                keys(level, lit: game.nextKey(after: model.gameKeys.after.draft, by: model.gameKeys.after.way))
                field(level)
                if passed { outcome(level) } else if let told = said.text { Text(told).fontWeight(.medium) }
                Spacer(minLength: 0)
                buttons(level)
            }
            .onAppear { begin() }
            .onChange(of: level) { begin() }
            .onDisappear { demo?.cancel() }
        }
    }

    private func progress(_ game: StartGame) -> some View {
        HStack(spacing: 5) {
            ForEach(game.levels, id: \.self) { level in
                let done = game.passed.contains(level)
                Image(systemName: done ? "checkmark.circle.fill" : level == game.level ? "circle.inset.filled" : "circle")
                    .foregroundStyle(done || level == game.level ? Color.accentColor : Color.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.number) / \(game.levels.count)")
    }

    private func bubble(_ words: String) -> some View {
        Text(words).padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.14)))
    }

    private func keys(_ level: StartGame.Level, lit: Int?) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(level.keys.enumerated()), id: \.offset) { place, key in
                Text(key.cap(magicKey)).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(place == lit ? Color.white : Color.primary)
                    .padding(.horizontal, 11).frame(minWidth: 34, minHeight: 30)
                    .background(RoundedRectangle(cornerRadius: 7).fill(place == lit ? Color.accentColor : Color(nsColor: .controlBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.secondary.opacity(0.35)))
            }
        }
    }

    private func field(_ level: StartGame.Level) -> some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder).controlSize(.large)
            .focused($fieldFocused)
            .accessibilityLabel(level.title)
            .onChange(of: text) { _, now in
                guard let heard = model.game?.put(now, by: model.gameKeys.way(for: level)), heard != .nothing else { return }
                said = heard
                if heard == .passed { PanelAccessibility.announce(tr("过关！", "You did it!")) }
            }
    }

    private func outcome(_ level: StartGame.Level) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            bubble(level.friendThanks)
            Label(tr("过关！", "You did it!"), systemImage: "checkmark.circle.fill").fontWeight(.semibold).foregroundStyle(.tint)
            Text(level.later(magicKey)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func buttons(_ level: StartGame.Level) -> some View {
        HStack(spacing: 14) {
            Button(tr("全部跳过", "Skip All")) { model.game?.skipAll() }.buttonStyle(.link)
            if !passed {
                Button(tr("跳过这关", "Skip This One")) { model.goOn(settings.config, skipping: true) }.buttonStyle(.link)
                if level != .improve, AXIsProcessTrusted() {
                    Button(tr("替我按", "Press It for Me")) { show(level) }.buttonStyle(.link)
                }
            }
            Spacer()
            if passed {
                Button(tr("下一步", "Next")) { model.goOn(settings.config) }.controlSize(.large).keyboardShortcut(.defaultAction)
            } else {
                Button(tr("重新开始", "Start Over")) { begin() }
            }
        }
    }

    private func begin() {
        demo?.cancel()
        clear()
        DispatchQueue.main.async { fieldFocused = true }
    }

    private func clear() {
        if StartView.draftOpen() { AllInOneIMEInputController.activeController?.cancelComposition() }
        said = .nothing
        model.gameKeys = StartGameKeys()
        text = model.game?.startText ?? ""
    }

    private func show(_ level: StartGame.Level) {
        begin()
        demo = Task {
            try? await Task.sleep(for: .milliseconds(400))
            await StartGameHand.press(level.keys, prefix: prefix, chord: chord) {
                !Task.isCancelled && model.game?.level == level && model.game?.levelPassed == false
            }
        }
    }
}
