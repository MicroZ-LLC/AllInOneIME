import AllInOneIMECore
import AllInOneIMEMac
import Foundation

enum FeatureDemo: String, CaseIterable {
    case magicKey, autocomplete, voice, clipboard, hideSensitive, translate

    static let size = CGSize(width: 296, height: 166)
    static let rest: TimeInterval = 1.2

    var plays: TimeInterval {
        switch self {
        case .magicKey: return 5.4
        case .autocomplete: return AutocompleteExampleText.current.timeline.length - AutocompleteExampleTimeline.rest
        case .voice: return 4.6
        case .clipboard: return 4.2
        case .hideSensitive: return 5.6
        case .translate: return TranslateDemo.plays
        }
    }

    var still: TimeInterval {
        switch self {
        case .magicKey: return 3.4
        case .autocomplete: return AutocompleteExampleText.current.timeline.pressStarts - 0.1
        case .voice: return 1.8
        case .clipboard: return 2.6
        case .hideSensitive: return 2.8
        case .translate: return TranslateDemo.still
        }
    }

    func time(after elapsed: TimeInterval) -> TimeInterval {
        min(max(elapsed, 0).truncatingRemainder(dividingBy: plays + Self.rest), plays)
    }

    var line: String {
        switch self {
        case .magicKey:
            guard let chord = UIText.magicChord.map({ MagicChord.name($0, language: UIText.language) }) else {
                return UIText.triggered(tr("打 @，说你想做什么", "Type @, then say what you want"))
            }
            return tr("按 \(chord)，说你想做什么", "Press \(chord), then say what you want")
        case .autocomplete: return tr("停一下，按 Tab 接受浅紫色的字", "Pause, then press Tab to take the violet text")
        case .voice: return tr("按住 fn 说话，松开成字", "Hold fn and talk; let go, and it's text")
        case .clipboard: return tr("找回之前复制的内容", "Bring back something you copied earlier")
        case .hideSensitive: return tr("先遮住邮箱、电话、卡号，再发给 AI", "Emails, phone and card numbers are covered before the AI sees them")
        case .translate: return tr("按住 Shift 2 秒，打的字就译好上屏", "Hold Shift for 2 seconds, and what you type goes in translated")
        }
    }

    static func share(_ time: TimeInterval, from start: TimeInterval, to end: TimeInterval) -> Double {
        min(max((time - start) / (end - start), 0), 1)
    }

    static func typed(_ text: String, _ share: Double) -> String { String(text.prefix(Int((Double(text.count) * share).rounded()))) }
}
