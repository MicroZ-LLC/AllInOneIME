import AllInOneIMECore

public enum PlacingApp: Equatable, Sendable {
    case native, nativeEditor
    case page, pageEditor, pageTellingNoField, pageTerminal
    case terminal

    public init(app: String?, isTerminal: Bool, isChromium: (String?) -> Bool) {
        if isTerminal {
            self = isChromium(app) ? .pageTerminal : .terminal
        } else if FieldInfo(app: app).tellsNoField, isChromium(app) {
            self = .pageTellingNoField
        } else if CodeEditors.contains(app) {
            self = isChromium(app) ? .pageEditor : .nativeEditor
        } else {
            self = isChromium(app) ? .page : .native
        }
    }
}

extension PlacingApp {
    public var isTerminal: Bool { self == .terminal || self == .pageTerminal }

    public var isCodeEditor: Bool { self == .nativeEditor || self == .pageEditor }

    public var typesTheKeyUnlessMarked: Bool { [.page, .pageEditor, .pageTellingNoField].contains(self) }

    public var mayHideItsSelection: Bool { self == .page || self == .pageEditor }

    public var selectsAReplacement: Bool { [.page, .pageEditor, .pageTerminal].contains(self) }

    public var undoesTypedTextByWord: Bool { self == .pageEditor }

    public var insertsOverItsSelection: Bool { isCodeEditor }

    public var leavesTheCaretShortOfLines: Bool { self == .page }

    public var pastesOnControlV: Bool { isTerminal || isCodeEditor }
}
