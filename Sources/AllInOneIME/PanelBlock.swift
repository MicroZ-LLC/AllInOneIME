import AllInOneIMEMac
import SwiftUI

struct PanelBlock<Accessory: View, Content: View>: View {
    let title: String
    let symbol: String
    var ground: PanelBlockGround = .plain
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(width: 18).accessibilityHidden(true)
                    Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(heading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(2)
                Spacer(minLength: 4)
                accessory
            }
            .padding(.horizontal, PanelRowShape.inset)
            content
        }
        .padding(.horizontal, 6).padding(.top, 7).padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panelBlock(ground, scheme)
    }

    private var heading: Color {
        guard ground == .comesBack, CandidateView.seesThrough else { return .panelQuiet }
        return Color(nsColor: NSColor(PanelBlockGround.heading(dark: scheme == .dark)))
    }
}

extension PanelBlock where Accessory == EmptyView {
    init(title: String, symbol: String, ground: PanelBlockGround = .plain, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, ground: ground, accessory: { EmptyView() }, content: content)
    }
}

extension View {
    func panelBlock(_ ground: PanelBlockGround = .plain, _ scheme: ColorScheme, radius: CGFloat = 16) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous), dark = scheme == .dark
        let fill = ground.fill(dark: dark)
        return background(shape.fill(LinearGradient(colors: [Color(fill.top), Color(fill.bottom)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(CandidateView.increasesContrast ? Color.primary.opacity(0.4) : Color(ground.edge(dark: dark)),
                                        lineWidth: 0.75))
            .clipShape(shape)
    }

    func blockText() -> some View { padding(.horizontal, PanelRowShape.inset).padding(.bottom, 4) }

    func panelRow() -> some View { modifier(PanelRowShape()) }

    func panelInk(_ tone: PanelInk.Tone) -> some View { modifier(PanelInk(tone: tone)) }
}

private extension Color {
    init(_ layer: PanelBlockGround.Layer) { self.init(nsColor: NSColor(layer.color).withAlphaComponent(layer.alpha)) }
}

private struct RowIsChosenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var rowIsChosen: Bool {
        get { self[RowIsChosenKey.self] }
        set { self[RowIsChosenKey.self] = newValue }
    }
}

struct PanelRowShape: ViewModifier {
    static let inset: CGFloat = 8
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .environment(\.rowIsChosen, hovering)
            .padding(.horizontal, Self.inset).padding(.vertical, 3)
            .background { if hovering { shape.fill(Color(nsColor: NSColor(PanelInk.chosenGround(scheme)))) } }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

struct PanelInk: ViewModifier {
    enum Tone {
        case plain, quiet, besideLight, waiting, done, failed

        var block: PanelBlockInk? {
            switch self {
            case .plain, .quiet, .besideLight: nil
            case .waiting: .waiting
            case .done: .done
            case .failed: .failed
            }
        }
    }

    let tone: Tone
    @Environment(\.rowIsChosen) private var chosen
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View { content.foregroundStyle(chosen ? chosenColor : color) }

    static func chosenGround(_ scheme: ColorScheme) -> PanelLight.RGB {
        PanelLight.chosenFill(dark: scheme == .dark, strong: CandidateView.increasesContrast)
    }

    private var color: Color {
        let dark = scheme == .dark
        if let block = tone.block { return Color(nsColor: NSColor(block.onBlocks(dark: dark))) }
        if tone == .besideLight, CandidateView.seesThrough { return Color(nsColor: NSColor(PanelBlockGround.heading(dark: dark))) }
        return tone == .plain ? .primary : .panelQuiet
    }

    private var chosenColor: Color {
        let plain = tone == .plain ? PanelLight.chosenInk : PanelLight.chosenQuiet(dark: scheme == .dark, strong: CandidateView.increasesContrast)
        return Color(nsColor: NSColor(tone.block?.onChosenRow(Self.chosenGround(scheme)) ?? plain))
    }
}
