import AllInOneIMECore
import AllInOneIMEMac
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

    init(_ icon: CandidateView.Icon, size: CGFloat) {
        self.init(IconToken(.symbol(icon.symbol, fallback: .settings), color: icon.token), size: size)
    }

    var body: some View {
        shown.frame(width: size, height: size).accessibilityHidden(true)
            .task(id: picturePath) { await loadPicture() }
    }

    private var shown: some View {
        let shape = RoundedRectangle(cornerRadius: size * IconLook.cornerShare, style: .continuous)
        return glyph.frame(width: size, height: size)
            .background(Color(nsColor: look.ground.nsColor), in: shape)
            .overlay(shape.strokeBorder(Color(nsColor: look.edge.nsColor), lineWidth: IconLook.edgeWidth))
    }

    private var look: IconLook {
        let dark = scheme == .dark
        return IconLook(token.color, dark: dark, on: PanelGround.behindText(dark: dark, seesThrough: true), strong: CandidateView.increasesContrast)
    }

    @ViewBuilder private var glyph: some View {
        if let picture, picture.path == picturePath {
            Image(nsImage: picture.image).resizable().scaledToFit()
                .frame(width: size * IconLook.pictureShare, height: size * IconLook.pictureShare)
        } else if case let .emoji(emoji, _) = token.glyph {
            Text(emoji).font(.system(size: size * IconLook.emojiShare))
        } else {
            Image(systemName: IconLook.lineSymbol(CandidateView.Icon(token.withoutPicture).symbol))
                .symbolRenderingMode(.monochrome)
                .font(.system(size: size * IconLook.symbolShare, weight: .regular))
                .foregroundStyle(Color(nsColor: NSColor(look.ink)))
        }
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
