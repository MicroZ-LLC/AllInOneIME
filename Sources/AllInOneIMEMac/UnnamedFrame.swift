enum UnnamedFrame {
    static let ownImage = "AllInOneIME", mark = "offset:0x"

    static func text(image: String, offset: Int) -> String {
        let place = String(offset, radix: 16)
        return image == ownImage ? "\(image) \(mark)\(place)" : "\(image) + 0x\(place)"
    }

    static func isOne(_ frame: String) -> Bool { frame.hasPrefix("\(ownImage) \(mark)") }
}
