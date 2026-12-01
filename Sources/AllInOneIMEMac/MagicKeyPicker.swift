import AllInOneIMECore

/// Settings → Common's magic key card, closed or open (owner, 2026-11-30). Closed, the card shows the key in use alone:
/// one big key with its symbol. A click on it, on Change, or Space or Return on it opens the row of keys it can be
/// (`Config.commandTriggers`) under it, inline; Esc, or the big key again, closes the row with nothing changed. A click
/// on a key of the open row (or Space or Return on it) chooses it (`choose`; the card saves it as `commandTrigger` at
/// once): the key turns into the magic key (`choosing`), then the row closes with it in use (`finish`, which gives the
/// symbol back). Pure logic, here in the Mac's library so that its tests reach it; the views stay with the settings
/// window.
public struct MagicKeyPicker: Equatable, Sendable {
    /// The row of keys shown.
    public private(set) var isOpen: Bool
    /// The key chosen in the open row while it turns into the magic key, before the row closes; nil otherwise.
    public private(set) var choosing: String?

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
    /// closed, a key is already being chosen, or `symbol` isn't one the magic key can be.
    public mutating func choose(_ symbol: String) -> Bool {
        guard isOpen, choosing == nil, Config.commandTriggers.contains(symbol) else { return false }
        choosing = symbol
        return true
    }

    /// The chosen key has turned into the magic key: the row closes, and its symbol is given back; nil when no key was
    /// being chosen (the row as it was).
    public mutating func finish() -> String? {
        guard let symbol = choosing else { return nil }
        choosing = nil
        isOpen = false
        return symbol
    }
}
