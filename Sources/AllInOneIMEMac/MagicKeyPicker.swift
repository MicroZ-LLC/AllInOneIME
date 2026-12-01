import AllInOneIMECore

/// Settings → Common's magic key card, closed or open (owner, 2026-11-30). Closed, the card shows the key in use alone:
/// one big key with its symbol. A click on it, on Change, or Space or Return on it opens under it, inline, the Mac
/// keyboard's number row (`row`), the keys it can be among them; Esc, or the big key again, closes the row with nothing
/// changed. A click on a key of the open row that it can be (`canChoose`), or Space or Return on it, chooses it (`choose`;
/// the card saves it as `commandTrigger` at once): the key turns into the magic key (`choosing`), then the row closes
/// with it in use (`finish`, which gives the symbol back). Pure logic, here in the Mac's library so that its tests reach
/// it; the views stay with the settings window.
public struct MagicKeyPicker: Sendable {
    /// The row of keys shown.
    public private(set) var isOpen: Bool
    /// The key chosen in the open row while it turns into the magic key, before the row closes; nil otherwise.
    public private(set) var choosing: String?

    /// The row's keys, left to right as the Mac keyboard's number row has them (owner, 2026-12-01), each printed as there:
    /// the symbol typed with Shift on top, the key's own under it. The magic key can be the symbols of all but three
    /// (`canChoose`); ( ) and _ are there as on the keyboard, dimmed.
    public static let row: [(symbol: String, base: String)] = [
        ("~", "`"), ("!", "1"), ("@", "2"), ("#", "3"), ("$", "4"), ("%", "5"), ("^", "6"), ("&", "7"), ("*", "8"),
        ("(", "9"), (")", "0"), ("_", "-"), ("+", "="),
    ]

    /// Whether the key of `symbol` can be chosen: a symbol the magic key is picked from (`Config.commandTriggers`).
    public static func canChoose(_ symbol: String) -> Bool { Config.commandTriggers.contains(symbol) }

    /// The row's keys' size where it can be `width` wide (the card's): the largest, on whole half points, with which the
    /// thirteen keys, the gaps between them and the frame around them (`gap`) are no wider, up to 40 pt (the owner's
    /// design's keys are 48 pt; 40 fits the default window); 24 pt at least.
    public static func keySize(forWidth width: Double) -> Double {
        var size = 40.0
        while size > 24, self.width(keySize: size) > width { size -= 0.5 }
        return size
    }

    /// Between two keys of `keySize`, and the frame around them, as the owner's design has them: 7 pt for a 48 pt key.
    public static func gap(forKeySize keySize: Double) -> Double { (keySize * gapRatio * 2).rounded() / 2 }

    /// How wide the row is with keys of `keySize`: the keys, the gaps between them and the frame's on either side.
    public static func width(keySize: Double) -> Double {
        Double(row.count) * keySize + Double(row.count + 1) * gap(forKeySize: keySize)
    }

    private static let gapRatio = 7.0 / 48

    public init(isOpen: Bool = false) {
        self.isOpen = isOpen
    }

    /// The big key (or Change) clicked: the row opens, or closes with nothing changed. Not while a key is being chosen:
    /// the row is closing with it.
    public mutating func toggle() {
        guard choosing == nil else { return }
        isOpen.toggle()
    }

    /// Esc: the row closes with nothing changed. True when the key was the row's (it was open), else false, for the
    /// window to handle; while a key is being chosen the row is closing anyway, and the key is taken.
    public mutating func close() -> Bool {
        guard isOpen else { return false }
        if choosing == nil { isOpen = false }
        return true
    }

    /// A key of the open row chosen: it starts turning into the magic key. False, and nothing happens, when the row is
    /// closed, a key is already being chosen, or `symbol` isn't one the magic key can be (a dimmed key of the row).
    public mutating func choose(_ symbol: String) -> Bool {
        guard isOpen, choosing == nil, Self.canChoose(symbol) else { return false }
        choosing = symbol
        return true
    }

    /// The chosen key has turned into the magic key: the row closes, and its symbol is given back; nil when no key was
    /// being chosen (the row as it was). The card saved the symbol as it was chosen, and only closes the row.
    @discardableResult
    public mutating func finish() -> String? {
        guard let symbol = choosing else { return nil }
        choosing = nil
        isOpen = false
        return symbol
    }
}
