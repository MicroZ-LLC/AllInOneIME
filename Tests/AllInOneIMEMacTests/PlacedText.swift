enum PlacedText {
    struct Trace {
        let asks: Int
        let steps: String

        init(_ told: String) {
            let parts = told.split(separator: " ", maxSplits: 1)
            asks = parts.first.flatMap { Int($0) } ?? .max
            steps = parts.count == 2 ? String(parts[1]) : ""
        }
    }

    static let apps = ["com.apple.TextEdit", "com.apple.dt.Xcode", "com.apple.Terminal", "com.google.Chrome", "com.tinyspeck.slackmacgap",
                       "com.microsoft.VSCode", "com.tencent.xinWeChat", "co.zeit.hyper"]

    static func recorded(for app: String) -> [String: Trace] { [:] }
}
