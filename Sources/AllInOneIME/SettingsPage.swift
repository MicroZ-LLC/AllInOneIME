import AllInOneIMECore
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case common, ai, commands, privacy, general
    case language, words
    case aiCommands, agent, notes
    case week

    var id: String { rawValue }

    static let sidebar: [SettingsPage] = [.common, .ai, .commands, .privacy, .general]

    static let commonSections: [CommonSection] = [.magicKey, .input, .commands, .clipboard, .autocomplete]

    var parent: SettingsPage? {
        switch self {
        case .common, .ai, .commands, .privacy, .general: return nil
        case .language: return .common
        case .words: return .language
        case .aiCommands, .agent, .notes: return .commands
        case .week: return .general
        }
    }

    var sidebarPage: SettingsPage { parent?.sidebarPage ?? self }

    var title: String {
        switch self {
        case .common: return tr("常用", "Common")
        case .ai: return tr("AI", "AI")
        case .commands: return tr("命令库", "Commands")
        case .privacy: return tr("隐私", "Privacy")
        case .general: return tr("通用", "General")
        case .language: return SettingsSpot.inputLanguages.title
        case .words: return tr("词库", "Dictionaries")
        case .aiCommands: return SettingsSpot.aiCommands.title
        case .agent: return "Agent"
        case .notes: return tr("笔记", "Notes", key: "settingsPage.notes")
        case .week: return WeekStatsText.sidebarTitle(language: UIText.language)
        }
    }

    var place: String { parent.map { $0.place + " › " + title } ?? title }

    var icon: CandidateView.Icon {
        switch self {
        case .common: return CandidateView.Icon(symbol: "star.fill", color: .systemBlue)
        case .ai: return CommandIcons.provider
        case .commands: return CommandIcons.commands
        case .privacy: return CandidateView.Icon(symbol: "hand.raised.fill", color: .systemBlue)
        case .general: return CommandIcons.advanced
        case .language: return CandidateView.Icon(symbol: "keyboard.fill", color: .systemBlue)
        case .words: return CandidateView.Icon(symbol: "character.book.closed.fill", color: .systemTeal)
        case .aiCommands: return CommandIcons.icon(for: .improve)
        case .agent: return CommandIcons.agent
        case .notes: return CommandIcons.icon(for: .note)
        case .week: return CommandIcons.icon(for: .stats)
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

enum CommonSection: CaseIterable {
    case magicKey, input, commands, clipboard, autocomplete
}

extension SettingsPage {
    var outlineSymbol: String { icon.symbol.replacingOccurrences(of: ".fill", with: "") }
}
