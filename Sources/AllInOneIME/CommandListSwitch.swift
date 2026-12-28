import AllInOneIMECore
import SwiftUI

struct CommandListSwitch: View {
    @ObservedObject var model: SettingsModel
    let id: String
    let name: String
    var inForm = false

    var body: some View {
        let trigger = model.config.commandTrigger
        let title = UIText.showInCommandList(trigger: trigger)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if !inForm { Image(systemName: "list.bullet").foregroundStyle(Color.quietText).frame(width: 20) }
                Text(title).fontWeight(.medium)
                Spacer()
                Toggle("", isOn: Binding(get: { model.config.showsInCommandList(id) }, set: { model.setShownInCommandList(id, $0) }))
                    .labelsHidden().toggleStyle(.settingsSwitch).controlSize(.small)
                    .accessibilityLabel(model.config.commandPrefix + name + " " + title)
            }
            Text(UIText.showInCommandListHelp(trigger: trigger)).foregroundStyle(Color.quietText)
                .font(.caption).fixedSize(horizontal: false, vertical: true).padding(.leading, inForm ? 0 : 28)
        }
        .padding(.leading, inForm ? 0 : 28)
    }
}
