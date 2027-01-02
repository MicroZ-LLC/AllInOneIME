import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsView {
    @ViewBuilder var connectionRows: some View {
        let chosen = model.config.ai
        switch chosen {
        case let .cli(agent):
            AISessionRows(model: model, agent: agent, status: model.aiFacts.status(chosen, config: model.config))
        case .provider(.bedrock): bedrockSettings
        case .provider(.hosted): hostedSettings
        case .provider(.apple): appleSettings
        case let .provider(provider): apiKeySettings(provider)
        }
        if chosen.provider != nil {
            HStack {
                Button(SettingsSpot.testConnection.title) { model.runTest() }
                    .disabled(model.testStatus == .running)
                switch model.testStatus {
                case .idle: EmptyView()
                case .running: ProgressView().controlSize(.small)
                case let .passed(text): Text("✓ \(text)").foregroundStyle(Color.doneText).textSelection(.enabled)
                case let .failed(text): Text("✗ \(text)").foregroundStyle(Color.errorText).textSelection(.enabled)
                }
            }
            .settingsRow(.testConnection, shown: model.spot)
        }
    }

    @ViewBuilder
    private func apiKeySettings(_ provider: Provider) -> some View {
        let settings = model.config.settings(for: provider)
        let suggested = SuggestedModel.suggested(for: provider)
        if !suggested.isEmpty {
            BlockPicker(tr("模型", "Model"), selection: providerModelSelection(provider)) {
                ForEach(suggested) { m in
                    Text(m.title + tr("　", "  ") + m.note).tag(m.id)
                }
                Text(tr("自定义…", "Custom…")).tag("custom")
            }.settingsRow(.model, shown: model.spot)
        }
        if suggested.isEmpty || customProviderModel || !suggested.contains(where: { $0.id == settings.model }) {
            LabeledContent(Self.modelIDTitle) {
                BlockField(title: Self.modelIDTitle, text: providerBinding(provider, \.model),
                           prompt: ProviderSettings.defaults(for: provider).model ?? tr("例如 ", "e.g. ") + Self.modelExample(provider))
                    .onSubmit { model.save() }
            }
        }
        LabeledContent("API key") {
            KeyRowContent(state: model.keyState(provider), missing: tr("还没有 API key", "No API key yet"),
                          prompt: tr("粘贴新的 API key", "Paste a new API key"),
                          removeTitle: { everywhere in
                              everywhere ? tr("从你所有的 Mac 上移除 \(UIText.name(provider)) 的 API key？",
                                              "Remove the key for \(UIText.name(provider)) from all your Macs?")
                                  : tr("从这台 Mac 上移除 \(UIText.name(provider)) 的 API key？",
                                       "Remove the key for \(UIText.name(provider)) from this Mac?")
                          },
                          removeMessage: tr("移除后，要再粘贴一次 key 才能用 \(UIText.name(provider))。",
                                            "To use \(UIText.name(provider)) again, you'll have to paste the key again."),
                          save: { model.saveKey($0, for: provider) },
                          remove: model.keySources[provider] == .keychain ? { model.removeKey(provider) } : nil,
                          editing: Binding(get: { editingKey == provider }, set: { editingKey = $0 ? provider : nil }))
        }.settingsRow(.apiKey, shown: model.spot)
        if let error = model.keyError { Text(error).foregroundStyle(Color.errorText) }
        let baseURLSet = model.providerSettings(provider).baseURL != nil
        DisclosureGroup(isExpanded: Binding(get: { aiMore.isExpanded(opensByItself: baseURLSet || model.spot == .baseURL) },
                                            set: { aiMore.click($0) })) {
            LabeledContent(SettingsSpot.baseURL.title) {
                BlockField(title: SettingsSpot.baseURL.title, text: providerBinding(provider, \.baseURL),
                           prompt: ProviderSettings.defaults(for: provider).baseURL ?? "")
                    .onSubmit { model.save() }
            }
            .settingsRow(.baseURL, shown: model.spot)
            if provider == .openai {
                LabeledContent {
                    Menu(tr("常用服务…", "Common Services…")) {
                        ForEach(CompatibleService.all) { service in
                            Button(service.name) { useService(service) }
                        }
                    }
                    .fixedSize()
                } label: {
                    explained(tr("兼容 OpenAI 的服务", "OpenAI-compatible services"),
                              tr("选一个会填好它的 Base URL，再在「自定义…」里填它的模型。", "Picking one fills in its base URL; then enter its model under Custom…."))
                }
            }
        } label: {
            Text(tr("更多…", "More…", key: "settings.more"))
        }
        .disclosureGroupStyle(RowDisclosureStyle())
    }

    private func useService(_ service: CompatibleService) {
        var settings = model.providerSettings(.openai)
        settings.baseURL = service.baseURL
        settings.model = service.model
        model.setProviderSettings(settings, for: .openai)
        customProviderModel = true
    }

    static var modelIDTitle: String { tr("模型 ID", "Model ID") }

    static func modelExample(_ provider: Provider) -> String {
        switch provider {
        case .anthropic: return "claude-sonnet-5-5"
        case .gemini: return "gemini-3.8-flash"
        case .openai: return "deepseek-chat"
        case .hosted, .apple: return ""
        case .bedrock: return "us.anthropic.claude-haiku-4-5-20251001-v1:0"
        }
    }

    private func providerBinding(_ provider: Provider, _ key: WritableKeyPath<ProviderSettings, String?>,
                                 empty: String? = nil, showsDefault: Bool = false) -> Binding<String> {
        Binding(
            get: {
                model.providerSettings(provider)[keyPath: key]
                    ?? (showsDefault ? model.config.settings(for: provider)[keyPath: key] : nil) ?? ""
            },
            set: { model.store.setProviderField(provider, key, to: $0, empty: empty) })
    }

    private func providerModelSelection(_ provider: Provider) -> Binding<String> {
        let suggested = SuggestedModel.suggested(for: provider)
        return Binding(
            get: {
                let current = model.config.settings(for: provider).model ?? ""
                return customProviderModel || !suggested.contains(where: { $0.id == current }) ? "custom" : current
            },
            set: { choice in
                customProviderModel = choice == "custom"
                guard choice != "custom" else { return }
                var settings = model.providerSettings(provider)
                settings.model = choice
                model.setProviderSettings(settings, for: provider)
            })
    }

    var modelSelection: Binding<String> {
        Binding(
            get: {
                customModel || !SuggestedModel.all.contains(where: { $0.id == model.config.modelId })
                    ? "custom" : model.config.modelId
            },
            set: { choice in
                if choice == "custom" {
                    customModel = true
                } else {
                    customModel = false
                    model.config.modelId = choice
                    model.save()
                }
            })
    }

    var modelIdBinding: Binding<String> {
        Binding(get: { model.config.modelId }, set: { model.store.setBedrockModelId($0) })
    }

    var regionBinding: Binding<String> {
        Binding(get: { model.config.region ?? "" }, set: { model.store.setBedrockRegion($0) })
    }
}
