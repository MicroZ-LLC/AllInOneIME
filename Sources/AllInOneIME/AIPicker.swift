import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
enum AILogos {
    private static var images: [String: NSImage] = [:]

    static func file(_ choice: AIChoice) -> String {
        switch choice {
        case .cli(.claude): return "claude"
        case .cli(.codex), .provider(.openai): return "openai"
        case .cli(.antigravity): return "antigravity"
        case .provider(.gemini): return "googlegemini"
        case .cli(.kiro): return "kiro"
        case .provider(.anthropic): return "anthropic"
        case .provider(.bedrock): return "amazonwebservices"
        case .provider(.apple): return "apple"
        case .provider(.hosted): return "panel-icon"
        }
    }

    static func image(_ choice: AIChoice) -> NSImage? {
        let name = file(choice)
        if let image = images[name] { return image }
        let url =
            choice == .provider(.hosted)
            ? Bundle.main.url(forResource: name, withExtension: "tiff")
            : Bundle.main.url(forResource: name, withExtension: "pdf", subdirectory: "AILogos")
        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        images[name] = image
        return image
    }

    static func initials(_ choice: AIChoice) -> String {
        if choice == .provider(.hosted) { return "A1" }
        return String(choice.name.split(separator: " ").prefix(2).compactMap(\.first))
    }
}

struct AILogoTile: View {
    let choice: AIChoice
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size / 4, style: .continuous).fill(Color.primary.opacity(0.06))
            if let image = AILogos.image(choice) {
                Image(nsImage: image).renderingMode(.template).resizable().interpolation(.high).scaledToFit()
                    .foregroundStyle(.primary).frame(width: size * 0.62, height: size * 0.62)
            } else {
                Text(AILogos.initials(choice)).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(.primary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct AIChosenRow: View {
    let choice: AIChoice
    let status: AIStatus
    let change: () -> Void

    var body: some View {
        Button(action: change) {
            HStack(spacing: 12) {
                AILogoTile(choice: choice, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    Text(choice.detail(status)).font(.callout).foregroundStyle(status.isProblem ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(tr("更换 ▾", "Change ▾")).foregroundStyle(Color.accentColor).fontWeight(.medium)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            tr("更换 AI", "Change the AI") + tr("：", ": ") + choice.name + tr("，", ", ", key: "ai.label.separator") + status.text)
    }
}

struct AIPickerState {
    typealias Groups = [(group: AIChoice.Group, choices: [AIChoice])]

    private(set) var chosen: AIChoice
    private(set) var groups: Groups
    private(set) var choosing = false
    private(set) var scrollTarget: AIChoice?

    init(chosen: AIChoice, groups: Groups) {
        self.chosen = chosen
        self.groups = groups
    }

    var visibleGroups: Groups { choosing ? groups : [] }

    mutating func update(chosen: AIChoice, groups: Groups) {
        self.chosen = chosen
        self.groups = groups
    }

    mutating func change() { choosing = true }

    mutating func cancel() {
        choosing = false
        scrollTarget = nil
    }

    mutating func pick(_ choice: AIChoice) {
        chosen = choice
        cancel()
    }

    mutating func pageLeft() { cancel() }

    mutating func show(search: String?, target: AIChoice?) {
        let wanted = target ?? search.flatMap(Self.named)
        choosing = (target != nil || search != nil) && wanted != chosen
        scrollTarget = choosing ? wanted.flatMap { wanted in groups.contains { $0.choices.contains(wanted) } ? wanted : nil } : nil
    }

    static func named(_ search: String) -> AIChoice? {
        let typed = search.lowercased().split(whereSeparator: \.isWhitespace)
        guard !typed.isEmpty else { return nil }
        return AIChoice.all.first { choice in
            let words = (choice.name + " " + choice.id).lowercased().split { !$0.isLetter && !$0.isNumber }
            return typed.allSatisfy { part in words.contains { $0.hasPrefix(part) } }
        }
    }
}

struct AIChoicesHeader: View {
    let cancel: () -> Void

    var body: some View {
        HStack {
            Text(SettingsSpot.provider.title).font(.system(size: 14, weight: .semibold))
            Spacer()
            Button(tr("取消", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
        }
    }
}

struct AIChoicesGrid: View {
    let chosen: AIChoice
    let groups: [(group: AIChoice.Group, choices: [AIChoice])]
    let status: (AIChoice) -> AIStatus
    let pick: (AIChoice) -> Void
    let cancel: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10, alignment: .top), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            AIChoicesHeader(cancel: cancel)
            ForEach(groups.indices, id: \.self) { index in
                let entry = groups[index]
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(entry.group.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        Text(entry.group.note).font(.callout).foregroundStyle(.secondary)
                    }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                        ForEach(entry.choices, id: \.self) { choice in
                            AIChoiceCard(choice: choice, status: status(choice), chosen: choice == chosen) { pick(choice) }
                                .id(choice)
                        }
                    }
                }
            }
        }
    }
}

struct AIChoiceCard: View {
    enum Tone: Equatable { case secondary, inUse }

    let choice: AIChoice
    let status: AIStatus
    let chosen: Bool
    let pick: () -> Void

    static func caption(_ status: AIStatus, chosen: Bool) -> (text: String, tone: Tone) {
        chosen ? (tr("正在使用", "In use"), .inUse) : (status.text, .secondary)
    }

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 7) {
                AILogoTile(choice: choice, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name).font(.system(size: 13, weight: .medium)).foregroundStyle(.primary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    let caption = Self.caption(status, chosen: chosen)
                    Text(caption.text).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(caption.tone == .inUse ? Color.accentColor : Color.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(chosen ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: chosen ? 2 : 1)
            }
            .background {
                if chosen {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.accentColor.opacity(0.18), lineWidth: 3).padding(-2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.name + tr("，", ", ", key: "ai.label.separator") + Self.caption(status, chosen: chosen).text)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct AISessionRows: View {
    @ObservedObject var model: SettingsModel
    let agent: SessionAgent
    let status: AIStatus
    @State private var startedOver = false

    var body: some View {
        switch status {
        case let .notInstalled(program):
            LabeledContent(tr("没装", "Not installed", key: "ai.status.notInstalled")) {
                Text(tr("装好 \(program) 后回到这里", "Install \(program), then come back here")).foregroundStyle(.secondary)
            }
        case .signedOut:
            LabeledContent(tr("怎么登录", "How to sign in")) {
                Text(tr("终端里运行 \(agent.signIn)", "Run \(agent.signIn) in Terminal")).textSelection(.enabled)
            }
        default:
            LabeledContent {
                Button(tr("重新开始", "Start Over")) {
                    startedOver = (try? ClaudeSessionMac.manager(agent).startOver()) != nil
                }
            } label: {
                let name = agent.displayName
                titled(
                    tr("对话", "Conversation"),
                    startedOver
                        ? tr("✓ 下一个问题开一个新对话", "✓ The next question starts a new conversation")
                        : UIText.triggered(
                            tr(
                                "每个 @question 都开一个新对话。「重新开始」现在就换一个；旧的还在 \(name) 的历史里，名字是「\(sessionName)」。",
                                "Each @question starts a new conversation. Start Over begins one now; the old one stays in \(name)'s history, as “\(sessionName)”."
                            )))
            }
            LabeledContent(tr("终端里接着聊", "Continue in Terminal")) {
                Text("⌘⏎").foregroundStyle(.secondary)
            }
        }
        Text(AIChoice.fallbackNote(model.config.fastProvider(model.aiFacts)))
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var sessionName: String {
        agent == .claude || agent == .codex
            ? SessionAgent.sessionName
            : ClaudeSessionMac.manager(agent).store.directory.lastPathComponent
    }
}
