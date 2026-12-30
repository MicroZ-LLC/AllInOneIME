import SwiftUI

private struct SettingsBlocksKey: EnvironmentKey {
    static let defaultValue = false
}

private struct BlockRowTintKey: _ViewTraitKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    var settingsBlocks: Bool {
        get { self[SettingsBlocksKey.self] }
        set { self[SettingsBlocksKey.self] = newValue }
    }
}

enum BlockLayout {
    static let spacing: CGFloat = 12
    static let page = EdgeInsets(top: 12, leading: 24, bottom: 24, trailing: 24)
    static let pageWidth: CGFloat = 760
    static let titleHeight: CGFloat = 32
    static let rowPadding: CGFloat = 16
    static let rowHeight: CGFloat = 44
    static let note = Font.system(size: 12)
}

struct BlockFormStyle: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BlockLayout.spacing) { configuration.content }
                .modifier(SettingsPageFrame())
        }
        .modifier(BlockRowStyles())
    }
}

struct BlockStackStyle: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: BlockLayout.spacing) { configuration.content }.modifier(BlockRowStyles())
    }
}

struct SettingsPageFrame: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(BlockLayout.page).frame(maxWidth: BlockLayout.pageWidth, alignment: .leading).frame(maxWidth: .infinity)
    }
}

struct BlockRowStyles: ViewModifier {
    func body(content: Content) -> some View {
        content.labeledContentStyle(BlockLabeledContentStyle()).environment(\.settingsBlocks, true)
    }
}

struct SheetFormStyles: ViewModifier {
    func body(content: Content) -> some View {
        content.formStyle(.grouped).labeledContentStyle(.automatic).toggleStyle(SheetSwitchStyle()).environment(\.settingsBlocks, false)
    }
}

struct SheetSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            Toggle(configuration).labelsHidden().toggleStyle(.settingsSwitch)
        } label: {
            configuration.label
        }
    }
}

struct BlockRow<Label: View, Control: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            control
        }
    }
}

struct BlockLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        BlockRow { configuration.label } control: { configuration.content }
    }
}

struct BlockToggle<Label: View>: View {
    let isOn: Binding<Bool>
    @ViewBuilder let label: Label
    @Environment(\.settingsBlocks) private var blocks

    init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) { (self.isOn, self.label) = (isOn, label()) }

    var body: some View {
        if blocks {
            BlockRow { label } control: { toggle.labelsHidden().toggleStyle(.settingsSwitch).controlSize(.small) }
        } else {
            toggle
        }
    }

    private var toggle: some View { Toggle(isOn: isOn) { label } }
}

extension BlockToggle where Label == Text {
    init(_ title: String, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(title) } }
}

struct WholePointHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width, height: size.height.rounded(.up))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(bounds.size))
    }
}

struct BlockPicker<Selection: Hashable, Choices: View, Label: View>: View {
    let selection: Binding<Selection>
    @ViewBuilder let choices: Choices
    @ViewBuilder let label: Label
    @Environment(\.settingsBlocks) private var blocks

    init(selection: Binding<Selection>, @ViewBuilder content: () -> Choices, @ViewBuilder label: () -> Label) {
        (self.selection, choices, self.label) = (selection, content(), label())
    }

    var body: some View {
        if blocks { BlockRow { label } control: { picker.labelsHidden().fixedSize() } } else { picker }
    }

    private var picker: some View {
        Picker(selection: selection) { choices } label: { label }.pickerStyle(.menu)
    }
}

extension BlockPicker where Label == Text {
    init(_ title: String, selection: Binding<Selection>, @ViewBuilder content: () -> Choices) {
        self.init(selection: selection, content: content) { Text(title) }
    }
}

struct BlockField: View {
    let title: String
    @Binding var text: String
    let prompt: String

    var body: some View {
        TextField("", text: $text).textFieldStyle(.plain).labelsHidden().multilineTextAlignment(.trailing).accessibilityLabel(title)
            .overlay(alignment: .trailing) {
                if text.isEmpty {
                    Text(prompt).foregroundStyle(Color.quietText).lineLimit(1).truncationMode(.middle).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

struct BlockSection<Header: View, Content: View, Footer: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let header: Header
    @ViewBuilder let footer: Footer
    @Environment(\.settingsBlocks) private var blocks

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        (self.content, self.header, self.footer) = (content(), header(), footer())
    }

    var body: some View {
        if blocks {
            _VariadicView.Tree(BlockRows(header: header, footer: footer)) { content }
        } else {
            Section { content } header: { header } footer: { footer }
        }
    }
}

extension BlockSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { EmptyView() }, footer: footer)
    }
}

extension BlockSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension BlockSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
    }
}

private struct BlockRows<Header: View, Footer: View>: _VariadicView_MultiViewRoot {
    let header: Header
    let footer: Footer

    @ViewBuilder func body(children: _VariadicView.Children) -> some View {
        if let last = children.last?.id {
            VStack(alignment: .leading, spacing: 8) {
                WholePointHeight { header.padding(.leading, 4) }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(children) { row in
                        WholePointHeight { row.frame(maxWidth: .infinity, minHeight: BlockLayout.rowHeight - 20, alignment: .leading) }
                            .padding(.horizontal, BlockLayout.rowPadding).padding(.vertical, 10)
                            .background { row[BlockRowTintKey.self] }
                        if row.id != last {
                            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, BlockLayout.rowPadding)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .blockGround()
                WholePointHeight { footer.padding(.horizontal, BlockLayout.rowPadding) }
            }
        }
    }
}

extension View {
    func blockRowTint(_ color: Color?) -> some View { listRowBackground(color)._trait(BlockRowTintKey.self, color) }
}
