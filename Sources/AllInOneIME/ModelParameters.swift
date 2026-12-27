import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

extension SettingsView {
    private var usesTemperature: Bool { model.config.provider == .bedrock || model.config.provider == .apple }

    private var effort: String? { model.config.provider.needsKey ? model.providerSettings(model.config.provider).effort : nil }

    private var defaultEffort: String? { ProviderSettings.defaults(for: model.config.provider).effort }

    var changesRequest: Bool {
        let defaults = Config.default
        return model.config.maxTokens != defaults.maxTokens || model.config.timeoutSeconds != defaults.timeoutSeconds
            || (usesTemperature && model.config.temperature != defaults.temperature) || (effort != nil && effort != defaultEffort)
    }

    @ViewBuilder var requestSection: some View {
        let defaults = Config.default
        if changesRequest {
            BlockSection {
                if model.config.maxTokens != defaults.maxTokens {
                    RestoreDefaultRow(title: tr("最多输出 \(model.config.maxTokens) tokens", "Up to \(model.config.maxTokens) output tokens"),
                                      note: RestoreDefaultRow.defaultIs("\(defaults.maxTokens)")) { model.config.maxTokens = defaults.maxTokens }
                }
                if usesTemperature, model.config.temperature != defaults.temperature {
                    RestoreDefaultRow(title: model.config.temperature.map { "temperature " + String(format: "%.1f", $0) }
                                          ?? tr("不发 temperature", "No temperature sent"),
                                      note: RestoreDefaultRow.defaultIs(defaults.temperature.map { String(format: "%.1f", $0) } ?? "-")) {
                        model.config.temperature = defaults.temperature
                    }
                }
                if model.config.timeoutSeconds != defaults.timeoutSeconds {
                    RestoreDefaultRow(title: tr("超时 \(Int(model.config.timeoutSeconds)) 秒", "Timeout \(Int(model.config.timeoutSeconds)) s"),
                                      note: RestoreDefaultRow.defaultIs(tr("\(Int(defaults.timeoutSeconds)) 秒", "\(Int(defaults.timeoutSeconds)) s"))) {
                        model.config.timeoutSeconds = defaults.timeoutSeconds
                    }
                }
                if let effort, effort != defaultEffort {
                    RestoreDefaultRow(title: tr("思考", "Thinking") + tr("：", ": ") + (effort.isEmpty ? tr("未设置", "Not set") : effort),
                                      note: RestoreDefaultRow.defaultIs(defaultEffort.map { $0.isEmpty ? tr("未设置", "Not set") : $0 } ?? tr("未设置", "Not set"))) {
                        model.store.setProviderField(model.config.provider, \.effort, to: "", empty: nil)
                    }
                }
            } header: {
                SectionTitle(tr("模型参数", "Model Settings"), icon: CommandIcons.provider)
            }
            .disabled(!model.canSave)
        }
    }
}
