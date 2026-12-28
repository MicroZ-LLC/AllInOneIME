import AllInOneIMECore
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case common, ai, commands, privacy, general
    case inputs, candidates, autocomplete, voice, clipboard
    case language, words
    case connection
    case aiCommands, agent, notes, scripts
    case updates, week, advanced, about

    var id: String { rawValue }

    static let sidebar: [SettingsPage] = [.common, .ai, .commands, .privacy, .general]

    var parent: SettingsPage? {
        switch self {
        case .common, .ai, .commands, .privacy, .general: return nil
        case .inputs, .candidates, .autocomplete, .voice, .clipboard, .language: return .common
        case .words: return .language
        case .aiCommands, .agent, .notes, .scripts: return .commands
        case .connection: return .ai
        case .updates, .week, .advanced, .about: return .general
        }
    }

    var listsScripts: Bool { self == .commands || self == .scripts }

    var sidebarPage: SettingsPage { parent?.sidebarPage ?? self }

    var title: String {
        switch self {
        case .common: return tr("打字", "Typing", key: "settingsPage.typing")
        case .ai: return tr("AI", "AI")
        case .commands: return tr("命令", "Commands", key: "settingsPage.commands")
        case .privacy: return tr("隐私", "Privacy")
        case .general: return tr("通用", "General")
        case .inputs, .language: return SettingsSpot.inputLanguages.title
        case .candidates: return SettingsSpot.candidateLayout.title
        case .autocomplete: return SettingsSpot.autocomplete.title
        case .voice: return SettingsSpot.voiceInput.title
        case .clipboard: return SettingsSpot.clipboardHistory.title
        case .connection: return tr("模型和连接", "Model and Connection")
        case .words: return tr("词库", "Dictionaries")
        case .aiCommands: return SettingsSpot.aiCommands.title
        case .agent: return "Agent"
        case .notes: return tr("笔记", "Notes", key: "settingsPage.notes")
        case .scripts: return tr("脚本、来源和建议", "Scripts, Sources and Suggestions")
        case .updates: return SettingsSpot.updates.title
        case .advanced: return tr("高级", "Advanced", key: "settingsPage.advanced")
        case .about: return tr("版本", "Version", key: "settingsPage.version")
        case .week: return WeekStatsText.sidebarTitle(language: UIText.language)
        }
    }

    var place: String { parent.map { $0.place + " › " + title } ?? title }

    var icon: CandidateView.Icon {
        switch self {
        case .common: return CandidateView.Icon(symbol: "keyboard.fill", color: .systemBlue)
        case .ai: return CommandIcons.provider
        case .commands: return CommandIcons.commands
        case .privacy: return CandidateView.Icon(symbol: "hand.raised.fill", color: .systemBlue)
        case .general: return CommandIcons.advanced
        case .inputs, .language: return CandidateView.Icon(symbol: "globe", color: .systemBlue)
        case .candidates: return CandidateView.Icon(symbol: "list.bullet", color: .systemBlue)
        case .autocomplete: return CandidateView.Icon(symbol: "text.cursor", color: .systemIndigo)
        case .voice: return CandidateView.Icon(symbol: "mic.fill", color: .systemPurple)
        case .clipboard: return CandidateView.Icon(symbol: "doc.on.clipboard.fill", color: .systemTeal)
        case .connection: return CommandIcons.provider
        case .words: return CandidateView.Icon(symbol: "character.book.closed.fill", color: .systemTeal)
        case .aiCommands: return CommandIcons.icon(for: .improve)
        case .agent: return CommandIcons.agent
        case .notes: return CommandIcons.icon(for: .note)
        case .scripts: return CommandIcons.scripts
        case .week: return CommandIcons.icon(for: .stats)
        case .updates: return CandidateView.Icon(symbol: "arrow.down.circle.fill", color: .systemBlue)
        case .advanced: return CommandIcons.advanced
        case .about: return CandidateView.Icon(symbol: "info.circle.fill", color: .systemBlue)
        }
    }

    var spots: [SettingsSpot] { SettingsSpot.allCases.filter { $0.page == self } }

    func matches(_ query: String, trigger: String = "@") -> Bool {
        let words = query.lowercased().replacingOccurrences(of: trigger, with: "@").split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        return words.allSatisfy { title.lowercased().contains($0) } || spots.contains { $0.matches(query, trigger: trigger) }
    }

    static func of(_ area: Doctor.Area) -> SettingsPage {
        switch area {
        case .inputMethod, .languagePacks: return .common
        case .provider, .connection, .appleIntelligence: return .ai
        case .permissions: return .privacy
        case .extensions: return .commands
        case .iCloudSync, .config, .updates, .secureInput, .recentErrors: return .general
        }
    }
}

extension SettingsPage {
    var outlineSymbol: String { icon.symbol.replacingOccurrences(of: ".fill", with: "") }
}
