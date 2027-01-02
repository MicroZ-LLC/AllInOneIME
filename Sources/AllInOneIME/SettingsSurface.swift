import AllInOneIMEMac
import AppKit
import SwiftUI

extension Color {
    static func settings(_ pick: @escaping @Sendable (Bool) -> PanelLight.RGB) -> Color { magicKey(pick) }

    init(_ rgb: PanelLight.RGB) { self.init(nsColor: NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)) }

    static let settingsBase = settings { $0 ? .init(hex: 0x1C1D28) : .init(hex: 0xF4F4F4) }
    private static let darkAccent = PanelLight.RGB(hex: 0xB3ACF8)
    static let settingsAccent = settings { $0 ? darkAccent : .init(hex: 0x5B50C8) }
    static let settingsSwitch = Color(PanelLight.RGB(hex: 0x8176E6))
    static let settingsGlow = Color(PanelLight.RGB(hex: 0x968CF5)).opacity(0.26)

    static func settingsChosen(dark strength: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            guard appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua else { return .black.withAlphaComponent(0.08) }
            return NSColor(srgbRed: darkAccent.red, green: darkAccent.green, blue: darkAccent.blue, alpha: strength)
        })
    }
}

struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var active

    func makeBody(configuration: Configuration) -> some View {
        let native = Toggle(configuration).toggleStyle(.switch)
        if #available(macOS 27, *), contrast != .increased {
            let dark = scheme == .dark, lit = configuration.isOn && active != .inactive
            native.tint(Color(PanelLight.RGB(hex: dark ? 0x7068FF : 0x5B50C8))).brightness(lit ? (dark ? 0.25 : 0.26) : 0)
        } else {
            native.tint(.settingsSwitch)
        }
    }
}

extension ToggleStyle where Self == SettingsSwitchStyle {
    static var settingsSwitch: SettingsSwitchStyle { SettingsSwitchStyle() }
}

struct SettingsGlow: View {
    private static let center = CGPoint(x: 60, y: 0), radius: CGFloat = 460
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark { glow }
    }

    private var glow: some View {
        GeometryReader { place in
            let frame = place.frame(in: .global)
            RadialGradient(colors: [Color.settingsGlow, .clear],
                           center: UnitPoint(x: (Self.center.x - frame.minX) / max(frame.width, 1), y: (Self.center.y - frame.minY) / max(frame.height, 1)),
                           startRadius: 0, endRadius: Self.radius)
        }
        .allowsHitTesting(false)
    }
}

struct LitFill: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let glow = Color(PanelLight.RGB(hex: 0xB0A8FF))
        if scheme == .dark {
            LinearGradient(colors: [glow.opacity(0.2), glow.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
        } else {
            Color.white.opacity(0.88)
        }
    }
}

struct BlockGround: ViewModifier {
    var lit = false
    var radius: CGFloat = 16
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background { (lit ? AnyView(LitFill()) : AnyView(Color.white.opacity(dark ? 0.065 : 0.88))).clipShape(shape) }.overlay(shape.strokeBorder(rim, lineWidth: contrast == .increased ? 1 : 0.75))
    }

    private var dark: Bool { scheme == .dark }

    private var rim: LinearGradient {
        if contrast == .increased { return LinearGradient(colors: [.primary.opacity(0.6)], startPoint: .top, endPoint: .bottom) }
        let (top, bottom): (Color, Color) = dark ? (.white.opacity(0.19), .white.opacity(0.06)) : (.black.opacity(0.07), .black.opacity(0.11))
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    func blockGround(lit: Bool = false, radius: CGFloat = 16) -> some View { modifier(BlockGround(lit: lit, radius: radius)) }
}

struct PageTitle: View {
    let title: String

    init(_ page: SettingsPage) { title = page.title }

    var body: some View {
        Text(title).font(.system(size: 26, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
            .frame(height: BlockLayout.titleHeight).accessibilityAddTraits(.isHeader)
    }
}

struct SettingsBlock<Control: View, Content: View>: View {
    let symbol: String
    let title: String
    var help: FeatureHelp?
    var isNew = false
    @ViewBuilder let control: Control
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 15)).frame(width: 20).accessibilityHidden(true)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    .minimumScaleFactor(0.75).allowsTightening(true).layoutPriority(1)
                if let help { HelpMark(help: help).padding(.leading, -4) }
                if isNew { NewDot() }
                Spacer(minLength: 4)
                control
            }
            .frame(height: 24)
            Spacer(minLength: 8)
            HStack(spacing: 8) { content }.frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .frame(maxWidth: .infinity, minHeight: 98, maxHeight: .infinity)
        .blockGround()
    }
}

struct SettingsLinkBlock: View {
    let symbol: String
    let title: String
    let value: String
    var isNew = false
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            SettingsBlock(symbol: symbol, title: title, isNew: isNew) {} content: {
                Text(value).font(.system(size: 16, weight: .medium)).lineLimit(1)
                    .minimumScaleFactor(0.75).allowsTightening(true)
                Spacer(minLength: 4)
                BlockChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NewMark.spoken(title + tr("：", ": ") + value, isNew))
    }
}

struct BlockChevron: View {
    var body: some View { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.quietText) }
}

struct BlockMore: View {
    let title: String
    let open: () -> Void

    var body: some View {
        Button(action: open) { BlockChevron().frame(width: 24, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.plain).padding(.trailing, -8)
            .accessibilityLabel(tr("\(title)的更多设置", "More settings for \(title)"))
    }
}
