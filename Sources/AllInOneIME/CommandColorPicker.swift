import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct CommandColorPicker: View {
    @Binding var color: String?
    let type: CustomCommand.CommandType

    var body: some View {
        HStack(spacing: 4) {
            Button { color = nil } label: {
                Text(tr("默认", "Default"))
                    .font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(color == nil ? Color.settingsSwitch : Color.secondary.opacity(0.4), lineWidth: color == nil ? 2 : 1))
            }
            .buttonStyle(.plain)
            .help(tr("默认", "Default"))
            ForEach(names, id: \.self) { name in
                Button { color = name } label: { swatch(name) }
                    .buttonStyle(.plain)
                    .help(IconToken.Color.named(name).map(UIText.name) ?? name)
                    .accessibilityLabel(IconToken.Color.named(name).map(UIText.name) ?? name)
            }
        }
    }

    private var names: [String] {
        guard let color, !IconToken.Color.names.contains(color.lowercased()), IconToken.Color.named(color) != nil else {
            return IconToken.Color.names
        }
        return IconToken.Color.names + [color]
    }

    private func swatch(_ name: String) -> some View {
        let chosen = color?.lowercased() == name.lowercased()
        return Circle()
            .fill(Color(nsColor: IconToken.Color.named(name).map(NSColor.icon) ?? .clear))
            .frame(width: 16, height: 16)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
            .padding(2)
            .overlay(Circle().strokeBorder(chosen ? Color.settingsSwitch : .clear, lineWidth: 2))
    }
}
