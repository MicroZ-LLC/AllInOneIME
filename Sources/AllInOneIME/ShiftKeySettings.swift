import AllInOneIMECore
import SwiftUI

extension SettingsView {
    var switchKeyRow: some View {
        LabeledContent {
            Picker("", selection: $model.config.switchKey) {
                ForEach(SwitchKey.allCases, id: \.self) { Text(UIText.name($0)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        } label: {
            if let note = UIText.switchKeyHelp(model.config.switchKey) {
                explained(SettingsSpot.switchKey.title, note)
            } else {
                Text(SettingsSpot.switchKey.title)
            }
        }
        .settingsRow(.switchKey, shown: model.spot)
    }
}

struct TranslateAsYouTypeRow: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        BlockToggle(isOn: $model.config.translateAsYouType) {
            titled(.translateAsYouType)
        }
        .settingsRow(.translateAsYouType, shown: model.spot)
        .onChange(of: model.config.translateAsYouType) {
            model.save()
            NewFeatures.shared.settle(.translateAsYouType)
        }
    }
}
