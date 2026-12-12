import AllInOneIMECore

/// OpenAI-compatible services offered under "Common Services…": their base URLs (a model to start
/// with only where its ID is long-standing; otherwise the model is typed in).
struct CompatibleService: Identifiable {
    let name: String
    let baseURL: String
    let model: String?
    var id: String { baseURL }

    static var all: [CompatibleService] {
        [
            CompatibleService(name: "OpenAI", baseURL: "https://api.openai.com/v1", model: "gpt-6-luna"),
            CompatibleService(name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat"),
            CompatibleService(name: tr("通义千问（阿里云百炼）", "Qwen (Alibaba Cloud Model Studio)"),
                              baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: nil),
            CompatibleService(name: tr("通义千问（海外）", "Qwen (international)"),
                              baseURL: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1", model: nil),
            CompatibleService(name: tr("Kimi（月之暗面）", "Kimi (Moonshot)"), baseURL: "https://api.moonshot.cn/v1", model: nil),
            CompatibleService(name: tr("智谱 GLM", "Zhipu GLM"), baseURL: "https://open.bigmodel.cn/api/paas/v4", model: nil),
            CompatibleService(name: tr("硅基流动", "SiliconFlow"), baseURL: "https://api.siliconflow.cn/v1", model: nil),
            CompatibleService(name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1", model: nil),
            CompatibleService(name: tr("本机 Ollama", "Ollama on this Mac"), baseURL: "http://localhost:11434/v1", model: nil),
        ]
    }
}
