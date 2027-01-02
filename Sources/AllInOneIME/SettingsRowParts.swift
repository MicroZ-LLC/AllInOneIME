import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct RestoreDefaultRow: View {
    let title: String
    var note: String? = nil
    let restore: () -> Void

    static func defaultIs(_ value: String) -> String { tr("默认是 \(value)。", "The default is \(value).") }

    var body: some View {
        LabeledContent {
            Button(tr("恢复默认", "Restore Default"), action: restore)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let note {
                    Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct SectionTitle: View {
    let title: String
    let icon: CandidateView.Icon

    init(_ title: String, icon: CandidateView.Icon) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(.primary).padding(.top, 6)
    }
}

@MainActor
func titled(_ title: String, _ note: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(note).font(.callout).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
func explained(_ title: String, _ note: String) -> some View { HelpTitle(title: title, help: FeatureHelp(title: title, line: note)) }

@MainActor
func titled(_ spot: SettingsSpot) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        if let help = spot.help { HelpTitle(title: spot.title, help: help) } else { Text(spot.title) }
        if let promise = spot.promise { Text(promise).font(.callout).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true) }
    }
}
