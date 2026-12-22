import AllInOneIMECore
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case common, ai
    case week
    case commands, more, about
    case plugins, agent, notes
    case inputAndKeys, suggestions, privacy, interface, advanced

    var id: String { rawValue }

    static let sidebar: [SettingsPage] = [.common, .ai, .week, .commands, .more, .about]

    static let groups: [SettingsPage] = [.inputAndKeys, .suggestions, .privacy, .interface, .advanced]

    static let commonSections: [CommonSection] = [.request, .magicKey, .input, .commands, .clipboard, .autocomplete]

    var parent: SettingsPage? {
        switch self {
        case .plugins, .agent, .notes: return .commands
        default: return Self.groups.contains(self) ? .more : nil
        }
    }

    var sidebarPage: SettingsPage { parent ?? self }

    var title: String {
        switch self {
        case .common: return tr("常用", "Common")
        case .ai: return tr("AI", "AI")
        case .week: return WeekStatsText.sidebarTitle(language: UIText.language)
        case .commands: return tr("命令库", "Commands")
        case .plugins: return tr("插件库", "Plugin Library")
        case .agent: return "Agent"
        case .notes: return tr("笔记", "Notes", key: "settingsPage.notes")
        case .more: return tr("更多设置", "More Settings")
        case .about: return tr("关于", "About")
        case .inputAndKeys: return tr("输入与按键", "Input and keys")
        case .suggestions: return tr("建议", "Suggestions")
        case .privacy: return tr("隐私", "Privacy")
        case .interface: return tr("界面与同步", "Interface and sync")
        case .advanced: return tr("高级", "Advanced")
        }
    }

    var place: String { parent.map { $0.title + " › " + title } ?? title }

    var icon: CandidateView.Icon {
        switch self {
        case .common: return CandidateView.Icon(symbol: "star.fill", color: .systemBlue)
        case .ai: return CommandIcons.provider
        case .week: return CommandIcons.icon(for: .stats)
        case .commands: return CommandIcons.commands
        case .plugins: return CommandIcons.plugins
        case .agent: return CommandIcons.agent
        case .notes: return CommandIcons.icon(for: .note)
        case .more: return CandidateView.Icon(symbol: "ellipsis", color: .systemGray)
        case .about: return CandidateView.Icon(symbol: "info", color: .systemBlue)
        case .inputAndKeys: return CandidateView.Icon(symbol: "keyboard.fill", color: .systemBlue)
        case .suggestions: return CandidateView.Icon(symbol: "list.bullet.rectangle.fill", color: .systemTeal)
        case .privacy: return CandidateView.Icon(symbol: "hand.raised.fill", color: .systemBlue)
        case .interface: return CandidateView.Icon(symbol: "macwindow", color: .systemIndigo)
        case .advanced: return CommandIcons.advanced
        }
    }

    var spots: [SettingsSpot] {
        self == .more ? Self.groups.flatMap(\.spots) : SettingsSpot.allCases.filter { $0.page == self }
    }

    func shownCount(_ config: Config) -> Int { spots.filter { $0.isShown(config) }.count }

    func matches(_ query: String, trigger: String = "@") -> Bool {
        let words = query.lowercased().replacingOccurrences(of: trigger, with: "@").split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        return words.allSatisfy { title.lowercased().contains($0) } || spots.contains { $0.matches(query, trigger: trigger) }
    }

    static func of(_ area: Doctor.Area) -> SettingsPage {
        switch area {
        case .inputMethod, .languagePacks: return .common
        case .iCloudSync: return .interface
        case .provider, .connection, .appleIntelligence: return .ai
        case .permissions: return .privacy
        case .extensions: return .commands
        case .config: return .advanced
        case .updates, .secureInput, .recentErrors: return .about
        }
    }
}

enum CommonSection: CaseIterable {
    case request, magicKey, input, commands, clipboard, autocomplete
}
