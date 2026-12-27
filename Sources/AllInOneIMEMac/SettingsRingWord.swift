import AppKit

enum SettingsRingWord {
    static func text(_ word: String, dark: Bool) -> NSAttributedString {
        let ink = SettingsRing.ink(dark: dark).cgColor()
        return NSAttributedString(string: word, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium),
                                                             .foregroundColor: NSColor(cgColor: ink) ?? .labelColor])
    }

    static func size(_ word: String) -> CGSize {
        let size = text(word, dark: true).size()
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    static func picture(_ word: String, dark: Bool) -> NSImage {
        NSImage(size: size(word), flipped: false) { _ in
            text(word, dark: dark).draw(at: .zero)
            return true
        }
    }
}
