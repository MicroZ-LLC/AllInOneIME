import AllInOneIMECore

public struct LearnedSummary: Equatable, Sendable {
    public var rows: Int
    public var weekStats: Bool
    public var keepsAnything: Bool

    public init(rows: Int, weekStats: Bool, keepsAnything: Bool) {
        (self.rows, self.weekStats, self.keepsAnything) = (rows, weekStats, keepsAnything)
    }

    public var canForgetAll: Bool { rows > 0 || weekStats || keepsAnything }

    public var withoutRows: String {
        keepsAnything
            ? tr("没有单独列出的，只记着一些次数和对话里用的语言", "Nothing to list, only some counts and conversations' languages are kept")
            : tr("还没有学到什么", "Nothing learned yet")
    }

    public var text: String {
        switch rows {
        case 0: return withoutRows
        case 1: return tr("学到了 1 项", "1 thing learned")
        default: return tr("学到了 \(rows) 项", "\(rows) things learned")
        }
    }
}
