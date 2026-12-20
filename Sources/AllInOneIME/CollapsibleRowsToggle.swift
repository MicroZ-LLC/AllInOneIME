import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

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
    var needsToggle: Bool { showsToggle && (expanded || hiddenCount > 0) }
}
