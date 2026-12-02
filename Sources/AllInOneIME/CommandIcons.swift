import AllInOneIMECore
import AppKit

/// The icons of the command list, like the colored squares of iOS Settings, as the Mac draws them: the core's tokens
/// (`IconToken`: one for each built-in command, one for each kind of custom command, a plugin's own or a puzzle piece,
/// a script extension's own emoji, image or symbol, an app's, a folder's or a file's own icon as Finder shows it, each
/// with the built-in one it falls back to), and the settings window's sections.
enum CommandIcons {
    static func icon(for command: Command) -> CandidateView.Icon { CandidateView.Icon(IconToken.command(command)) }

    /// A plugin's own icon, or a puzzle piece (a chain link for a link plugin).
    static func icon(for plugin: InstalledPlugin) -> CandidateView.Icon { CandidateView.Icon(IconToken.plugin(plugin)) }

    /// A script extension's icon: its emoji, its image file, or its SF Symbol; else one for what it does, in
    /// teal (Raycast's red for a Raycast script).
    static func icon(for script: ScriptCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.script(script)) }

    static let scripts = CandidateView.Icon(symbol: "terminal.fill", color: .systemTeal)

    /// An extension's image file, read again only when its modification date changes (the list is drawn on each
    /// key: a stat then, not a read).
    private static var images: [String: (date: Date?, image: NSImage?)] = [:]

    static func image(_ path: String) -> NSImage? {
        let date = FileDate.own(path)
        if let known = images[path], known.date == date { return known.image }
        let image = date == nil ? nil : NSImage(contentsOfFile: path)
        images[path] = (date, image)
        return image
    }

    /// A custom command's own icon, or one for its type.
    static func icon(for custom: CustomCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.custom(custom)) }

    /// The settings window's sections, like System Settings: a colored square with a symbol.
    static let input = CandidateView.Icon(symbol: "keyboard.fill", color: .systemGray)
    static let translate = CandidateView.Icon(symbol: "translate", color: .systemBlue)
    /// The Commands page's: ⌘, as a command without an icon of its own has it (`IconToken.Builtin.command`), never "@":
    /// the magic key that opens the commands is the user's choice.
    static let commands = CandidateView.Icon(symbol: "command", color: .systemIndigo)
    static let plugins = CandidateView.Icon(symbol: "puzzlepiece.extension.fill", color: .systemPink)
    static let provider = CandidateView.Icon(symbol: "cpu.fill", color: .systemTeal)
    /// Settings → Agent: `@agent`'s own.
    static var agent: CandidateView.Icon { icon(for: .agent) }
    static let advanced = CandidateView.Icon(symbol: "gearshape.2.fill", color: .systemGray)

    /// A background task's state in `@tasks`.
    static func icon(for progress: AgentSession.Progress) -> CandidateView.Icon { CandidateView.Icon(IconToken.progress(progress)) }

    /// "blue", "systemBlue" or "#34C759"; nil for anything else (`IconToken.Color.named`).
    static func color(_ name: String?) -> NSColor? { IconToken.Color.named(name).map(NSColor.icon) }
}

extension CandidateView.Icon {
    /// `token` as the Mac draws it: a built-in icon as its SF Symbol; a symbol the Mac doesn't have (one a custom command,
    /// a plugin or a script extension named) as the token's fallback; an emoji instead of the square; an image file, or
    /// the fallback when it can't be read; an app's, a folder's or a file's own icon (`CandidateView.itemIcon`), the
    /// fallback until it is in.
    init(_ token: IconToken) {
        let color = NSColor.icon(token.color), fallback = token.fallback.appleSymbol
        switch token.glyph {
        case let .builtin(builtin):
            self.init(symbol: builtin.appleSymbol, color: color)
        case let .symbol(name, _):
            self.init(symbol: NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? fallback : name, color: color)
        case let .emoji(emoji, _):
            self.init(symbol: fallback, color: color, emoji: emoji)
        case let .image(path, _):
            self.init(symbol: fallback, color: color, image: CommandIcons.image(path) != nil ? path : nil)
        case let .item(path, _):
            self.init(symbol: fallback, color: color, item: path)
        }
    }
}

// MARK: - Symbols as the panel draws them

extension CandidateView {
    private struct SymbolKey: Hashable {
        var name: String
        var pointSize: CGFloat
        var color: NSColor
        var dark: Bool
        var inked: Bool
        var weight: NSFont.Weight
    }
    private static var symbols: [SymbolKey: NSImage] = [:]

    /// An SF Symbol in `color` (`inked`: a little darker on light, lighter on dark, as on an icon's tinted square), made
    /// once for each appearance: drawn with each key, it isn't looked up and colored again. Semibold as on an icon's
    /// square; one in a line of text (`status`) as heavy as the text. Nil: no such symbol.
    static func symbol(_ name: String, pointSize: CGFloat, color: NSColor, dark: Bool, inked: Bool = false,
                       weight: NSFont.Weight = .semibold) -> NSImage? {
        let key = SymbolKey(name: name, pointSize: pointSize, color: color, dark: dark, inked: inked, weight: weight)
        if let image = symbols[key] { return image }
        var ink = color
        if inked, let rgb = color.usingColorSpace(.sRGB) {
            ink = (dark ? rgb.blended(withFraction: 0.15, of: .white) : rgb.blended(withFraction: 0.22, of: .black)) ?? rgb
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
            return nil
        }
        if symbols.count > 200 { symbols.removeAll(keepingCapacity: true) }
        symbols[key] = image
        return image
    }

    /// The status line's `text` after its symbol (`PanelModel.statusIcon`), as a symbol goes in a line of text: the
    /// text's size and weight, on its baseline, the rows' icon gap after it. Voice input's: a microphone in red while it
    /// listens, a waveform dimmed while it recognizes. No symbol, or none on this Mac: `text` as it is.
    static func status(_ text: NSAttributedString?, icon: PanelModel.StatusIcon?, dark: Bool) -> NSAttributedString? {
        let font = Fonts.status, color: NSColor = icon == .listening ? .systemRed : .secondaryLabelColor
        guard let text, let icon, let image = symbol(icon.appleSymbol, pointSize: font.pointSize, color: color, dark: dark,
                                                     weight: .regular) else { return text }
        let attachment = NSTextAttachment()
        attachment.image = image
        // On the text's baseline: a symbol's alignment rect runs from its baseline to its cap height.
        attachment.bounds = NSRect(origin: NSPoint(x: 0, y: -image.alignmentRect.minY), size: image.size)
        let line = NSMutableAttributedString(attachment: attachment)
        // The color too, should the text system tint the symbol as a template with it.
        line.addAttributes([.font: font, .foregroundColor: color], range: NSRange(location: 0, length: line.length))
        // The gap: a space made as wide (kerning the symbol itself moves nothing).
        let space = (" " as NSString).size(withAttributes: [.font: font]).width
        line.append(NSAttributedString(string: " ", attributes: [.font: font, .kern: Metrics.iconGap - space]))
        line.append(text)
        return line
    }
}

extension NSColor {
    /// An icon's color: the system's colors (they follow the appearance), a gray, or an exact sRGB one.
    static func icon(_ color: IconToken.Color) -> NSColor {
        switch color {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .teal: return .systemTeal
        case .cyan: return .systemCyan
        case .blue: return .systemBlue
        case .indigo: return .systemIndigo
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .brown: return .systemBrown
        case .gray: return .systemGray
        case let .grayscale(white): return NSColor(white: CGFloat(white), alpha: 1)
        case let .rgb(red, green, blue):
            return NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
        }
    }
}
