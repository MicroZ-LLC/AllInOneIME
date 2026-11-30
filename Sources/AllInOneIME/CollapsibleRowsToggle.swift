import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

/// The toggle row under a long list (`CollapsedRows`): "Show all N … ▸" or "Show less ▴", in the accent color like
/// Settings → AI's Change ▾ (`AIChosenRow`). The whole row is the button (a click, Space or Return); the rows come and go
/// animated. VoiceOver reads its text and whether the list is collapsed or expanded.
struct CollapsibleRowsToggle: View {
    let rows: CollapsedRows
    let kind: CollapsedRows.Kind
    let toggle: () -> Void

    var body: some View {
        Button(action: flip) {
            HStack {
                Text(rows.toggleTitle(kind)).foregroundStyle(Color.accentColor).fontWeight(.medium)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Space presses a button with the focus; Return too, here.
        .onKeyPress(.return) {
            flip()
            return .handled
        }
        .accessibilityLabel(rows.toggleAccessibilityLabel(kind))
        .accessibilityValue(rows.expanded ? tr("已展开", "expanded") : tr("已收起", "collapsed"))
    }

    private func flip() { withAnimation { toggle() } }
}

extension CollapsedRows {
    /// The toggle row is drawn only when it changes something: rows hidden, or the list open (Show less).
    var needsToggle: Bool { showsToggle && (expanded || hiddenCount > 0) }
}
