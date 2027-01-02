import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct SettingsSidebarList: View {
    let page: SettingsPage
    let issues: [Doctor.Finding]
    let updates: Int
    let full: Bool
    let pick: (SettingsPage) -> Void
    @ObservedObject var news = NewFeatures.shared

    var body: some View {
        List(selection: Binding(get: { page.sidebarPage }, set: { if let new = $0, new != page.sidebarPage { pick(new) } })) {
            ForEach(SettingsPage.sidebar) { item in
                row(item)
                    .simultaneousGesture(TapGesture().onEnded { pick(item) }, including: page != item && page.sidebarPage == item ? .all : .subviews)
                    .accessibilityAction { pick(item) }
                    .tag(item)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private func row(_ item: SettingsPage) -> some View {
        let row = SettingsSidebarRow(page: item, worst: Self.worst(issues) { $0.sidebarPage == item },
                                     updates: item == .commands ? updates : 0, full: full, selected: item == page.sidebarPage,
                                     isNew: news.leads(toSidebar: item))
        if item == SettingsPage.sidebar.first {
            row.background(SettingsSidebarPill(page: page))
        } else {
            row
        }
    }

    static func worst(_ issues: [Doctor.Finding], on matches: (SettingsPage) -> Bool) -> Doctor.Status? {
        issues.filter { matches(SettingsPage.of($0.area)) }.map(\.status).min()
    }
}
