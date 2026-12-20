import AllInOneIMECore
import Foundation

enum MagicKeyNames {
    private static let bases = ["~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8",
                                "(": "9", ")": "0", "_": "-", "+": "="]

    static func spoken(_ symbol: String) -> String {
        switch symbol {
        case "~": return tr("波浪号", "tilde")
        case "!": return tr("感叹号", "exclamation mark")
        case "@": return tr("at 符号", "at sign")
        case "#": return tr("井号", "number sign")
        case "$": return tr("美元符号", "dollar sign")
        case "%": return tr("百分号", "percent sign")
        case "^": return tr("脱字符", "caret")
        case "&": return tr("和号", "ampersand")
        case "*": return tr("星号", "asterisk")
        case "(": return tr("左括号", "left parenthesis")
        case ")": return tr("右括号", "right parenthesis")
        case "_": return tr("下划线", "underscore")
        case "+": return tr("加号", "plus sign")
        case "|": return tr("竖线", "vertical bar")
        default: return symbol
        }
    }

    static func legends(_ symbol: String) -> (top: String, bottom: String) {
        if symbol == "|" { return ("|", "\\") }
        return (symbol, bases[symbol] ?? "")
    }

    static func scale(_ legend: String, alone: Bool = false) -> CGFloat {
        guard alone else {
            switch legend {
            case "~": return 20 / 15
            case "`": return 15 / 12
            case "*": return 1.25
            default: return 1
            }
        }
        switch legend {
        case "~": return 1.35
        case "*": return 1.25
        case "|", "\\": return 0.88
        case "@": return 0.95
        default: return 1
        }
    }

    static func onLine(_ legend: String) -> Bool { legend == "`" || legend == "_" }
}
