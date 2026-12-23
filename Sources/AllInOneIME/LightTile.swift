import AllInOneIMECore
import SwiftUI

struct LightTile: View {
    let token: IconToken
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var scheme
    @State private var picture: (path: String, image: NSImage)?

    init(_ token: IconToken, size: CGFloat = 28) {
        self.token = token
        self.size = size
    }

    var body: some View {
        shown.frame(width: size, height: size).accessibilityHidden(true)
            .task(id: picturePath) { await loadPicture() }
    }

    @ViewBuilder private var shown: some View {
        if let picture, picture.path == picturePath {
            Image(nsImage: picture.image).resizable().scaledToFit()
        } else if case let .emoji(emoji, _) = token.glyph {
            Text(emoji).font(.system(size: size * 0.8))
        } else {
            tile
        }
    }

    private var tile: some View {
        let icon = CandidateView.Icon(token.withoutPicture)
        let tone = token.color.tone(dark: scheme == .dark)
        return Image(systemName: icon.symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(Color(nsColor: NSColor(tone.ink)))
            .frame(width: size, height: size)
            .background(Color(nsColor: NSColor(tone.ground)), in: RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }

    private var picturePath: String? {
        if case let .image(path, _) = token.glyph { path } else { nil }
    }

    private func loadPicture() async {
        guard let path = picturePath else { return picture = nil }
        picture = await Self.image(at: path).map { (path, $0) }
    }

    private nonisolated static func image(at path: String) async -> NSImage? {
        guard let image = NSImage(contentsOfFile: path), image.isValid else { return nil }
        return image
    }
}

private extension IconToken {
    var withoutPicture: IconToken {
        if case .image = glyph { IconToken(fallback, color: color) } else { self }
    }
}
