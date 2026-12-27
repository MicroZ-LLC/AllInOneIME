import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct SettingsSidebarList: View {
    let page: SettingsPage
    let config: Config
    let issues: [Doctor.Finding]
    let updates: Int
    let full: Bool
    let pick: (SettingsPage) -> Void
    @StateObject var hover = HoverOpening()

    var body: some View {
        List(selection: Binding(get: { page.sidebarPage }, set: { if let new = $0, new != page.sidebarPage { pick(new) } })) {
            ForEach(SettingsPage.sidebar) { item in
                if item == .more {
                    Divider().padding(.horizontal, 6).padding(.vertical, 2)
                        .selectionDisabled()
                }
                row(item)
                    .simultaneousGesture(TapGesture().onEnded { pick(item) }, including: page.parent == item ? .all : .subviews)
                    .accessibilityAction { pick(item) }
                    .tag(item)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .onChange(of: page) { hover.leave() }
        .onDisappear { hover.leave() }
    }

    @ViewBuilder private func row(_ item: SettingsPage) -> some View {
        let row = SettingsSidebarRow(
            page: item, worst: Self.worst(issues) { $0.sidebarPage == item },
            updates: item == .commands ? updates : 0, full: full, selected: item == page.sidebarPage)
        if item == .more {
            row
                .onHover { hover.pointer(over: .icon, $0) }
                .popover(isPresented: $hover.open, arrowEdge: .trailing) {
                    MoreGroupsPopover(config: config, issues: issues) { group in
                        hover.leave()
                        pick(group)
                    }
                    .onHover { hover.pointer(over: .popover, $0) }
                    .interactiveDismissDisabled()
                }
        } else if item == SettingsPage.sidebar.first {
            row.background(SettingsSidebarPill(page: page))
        } else {
            row
        }
    }

    static func worst(_ issues: [Doctor.Finding], on matches: (SettingsPage) -> Bool) -> Doctor.Status? {
        issues.filter { matches(SettingsPage.of($0.area)) }.map(\.status).min()
    }
}

struct MoreGroupsPopover: View {
    let config: Config
    let issues: [Doctor.Finding]
    let open: (SettingsPage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(SettingsPage.more.title).font(.headline).padding(.horizontal, 8).padding(.bottom, 4)
            ForEach(SettingsPage.groups) { group in
                let worst = SettingsSidebarList.worst(issues) { $0 == group }
                Button {
                    open(group)
                } label: {
                    label(group, worst)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SettingsSidebarRow.spoken(group, worst))
            }
        }
        .padding(10)
        .frame(width: 270)
    }

    private func label(_ group: SettingsPage, _ worst: Doctor.Status?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: group.outlineSymbol).font(.system(size: 14)).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(group.title)
                Text(group.spots.filter { $0.isShown(config) }.map(\.title).joined(separator: tr("、", ", ")))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if let worst {
                Circle().fill(TroubleshootSheet.color(worst)).frame(width: 8, height: 8).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .contentShape(Rectangle())
        .hoverHighlight(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

extension SettingsPage {
    var outlineSymbol: String { icon.symbol.replacingOccurrences(of: ".fill", with: "") }
}
