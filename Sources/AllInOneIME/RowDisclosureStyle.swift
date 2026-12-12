import SwiftUI

/// A disclosure drawn as a row of the card: the whole row opens and folds it, its chevron at the end (where the other
/// rows' buttons are), what it holds as rows under it; the default style's chevron before the label would push the
/// icon out of the other rows' column. VoiceOver still reads it as a disclosure, collapsed or expanded.
struct RowDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation { configuration.isExpanded.toggle() }
        } label: {
            HStack {
                configuration.label
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if configuration.isExpanded {
            configuration.content
        }
    }
}
