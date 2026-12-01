import AllInOneIMECore
import Foundation

/// Eight made-up plugins of every kind, two with preferences (an API key, a city): Settings → Commands → Plugins long
/// enough to collapse (`CollapsedRows`; the README's images, `--settings-image … plugins=many`). In memory only, never the
/// user's: their folders are nowhere, and the plugins folder is neither read nor written while they are shown.
enum PluginSamples {
    /// The plugins Settings lists instead of the plugins folder's while set (`SettingsModel.refreshPlugins`); nil: the
    /// folder's.
    @MainActor static var shown: [InstalledPlugin]?

    /// By name, as the plugins folder lists its folders.
    static var plugins: [InstalledPlugin] {
        let apiKey = PluginPreference(name: "apiKey", kind: .password, title: LocalizedText(en: "API key", zh: "API 密钥"))
        let city = PluginPreference(name: "city", kind: .text, title: LocalizedText(en: "City", zh: "城市"), defaultValue: "Berlin")
        return [
            plugin("currency", .script, "Convert currencies", "换算货币", icon: "dollarsign.circle", color: "green",
                   hosts: ["rates.example.com"], preferences: [apiKey]),
            plugin("define", .link, "Look up a word in the dictionary", "查词典", icon: "book.closed", color: "brown",
                   url: "https://dictionary.example.com/search?q={input}"),
            plugin("emoji", .prompt, "Add fitting emoji", "加上合适的表情", icon: "face.smiling", color: "yellow"),
            plugin("maps", .link, "Search on the map", "在地图上搜索", icon: "map", color: "red",
                   url: "https://maps.example.com/?q={input}"),
            plugin("poem", .prompt, "Turn the text into a short poem", "把文字改写成一首短诗", icon: "text.quote", color: "purple"),
            plugin("stock", .script, "Stock quotes", "股票行情", icon: "chart.line.uptrend.xyaxis", color: "teal",
                   hosts: ["quotes.example.com"]),
            plugin("timezone", .script, "The time in other cities", "各地的时间", icon: "clock", color: "indigo", local: true),
            plugin("weather", .script, "Weather forecast", "天气预报", icon: "cloud.sun", color: "blue",
                   hosts: ["weather.example.com"], preferences: [city]),
        ]
    }

    private static func plugin(_ name: String, _ type: PluginManifest.PluginType, _ en: String, _ zh: String, icon: String,
                               color: String, hosts: [String] = [], url: String? = nil, preferences: [PluginPreference] = [],
                               local: Bool = false) -> InstalledPlugin {
        var manifest = PluginManifest(name: name, version: "1.2.0", type: type, summary: LocalizedText(en: en, zh: zh),
                                      script: type == .script ? "index.js" : nil,
                                      prompt: type == .prompt ? en + "." : nil, hosts: hosts, url: url)
        (manifest.icon, manifest.color, manifest.preferences) = (icon, color, preferences)
        let nowhere = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-sample-plugins/\(name)")
        return InstalledPlugin(manifest: manifest, directory: nowhere, isLocal: local)
    }
}

extension PluginStore {
    /// The plugins in `folder` (`load(from:)`), or `shown` instead without reading it (`PluginSamples.shown`).
    static func load(from folder: URL, or shown: [InstalledPlugin]?) -> (plugins: [InstalledPlugin], skipped: [Skipped]) {
        shown.map { (plugins: $0, skipped: []) } ?? load(from: folder)
    }
}
