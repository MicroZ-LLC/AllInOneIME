import AllInOneIMECore

public struct MagicKeyPicker: Sendable {
    public private(set) var isOpen: Bool
    public private(set) var choosing: String?

    public static let row: [(symbol: String, base: String)] = [
        ("~", "`"), ("!", "1"), ("@", "2"), ("#", "3"), ("$", "4"), ("%", "5"), ("^", "6"), ("&", "7"), ("*", "8"),
        ("(", "9"), (")", "0"), ("_", "-"), ("+", "="),
    ]

    public static func canChoose(_ symbol: String) -> Bool { Config.commandTriggers.contains(symbol) }

    public static func keySize(forWidth width: Double) -> Double {
        var size = 40.0
        while size > 24, self.width(keySize: size) > width { size -= 0.5 }
        return size
    }

    public static func gap(forKeySize keySize: Double) -> Double { (keySize * gapRatio * 2).rounded() / 2 }

    public static func width(keySize: Double) -> Double {
        Double(row.count) * keySize + Double(row.count + 1) * gap(forKeySize: keySize)
    }

    private static let gapRatio = 7.0 / 48

    public init(isOpen: Bool = false) {
        self.isOpen = isOpen
    }

    public mutating func toggle() {
        guard choosing == nil else { return }
        isOpen.toggle()
    }

    public mutating func close() -> Bool {
        guard isOpen else { return false }
        if choosing == nil { isOpen = false }
        return true
    }

    public mutating func choose(_ symbol: String) -> Bool {
        guard isOpen, choosing == nil, Self.canChoose(symbol) else { return false }
        choosing = symbol
        return true
    }

    @discardableResult
    public mutating func finish() -> String? {
        guard let symbol = choosing else { return nil }
        choosing = nil
        isOpen = false
        return symbol
    }
}
