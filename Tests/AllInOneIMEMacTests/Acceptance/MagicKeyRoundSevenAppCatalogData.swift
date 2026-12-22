import Foundation

enum MagicKeyRoundSevenAppCatalogData {
    static let rows: [(api: String, key: String, chinese: String, translations: [String: String])] = [
        (api: "recommended", key: "Recommended", chinese: "推荐", translations: ["zh-Hant": "推薦", "de": "Empfohlen", "es": "Recomendada", "fr": "Recommandée", "ja": "おすすめ", "ko": "추천", "pt-BR": "Recomendada"]),
        (api: "tryAnother", key: "Pick another", chinese: "换一个", translations: ["zh-Hant": "換一個", "de": "Andere wählen", "es": "Elegir otra", "fr": "En choisir une autre", "ja": "別のにする", "ko": "다른 것 선택", "pt-BR": "Escolher outra"]),
        (api: "useAnyway", key: "Use anyway", chinese: "仍然使用", translations: ["zh-Hant": "仍然使用", "de": "Trotzdem verwenden", "es": "Usar igualmente", "fr": "Utiliser quand même", "ja": "このまま使う", "ko": "그래도 사용", "pt-BR": "Usar mesmo assim"]),
        (api: "Spotlight (id 64)", key: "Spotlight", chinese: "聚焦", translations: ["zh-Hant": "聚焦", "de": "Spotlight", "es": "Spotlight", "fr": "Spotlight", "ja": "Spotlight", "ko": "Spotlight", "pt-BR": "Spotlight"]),
    ]
}
