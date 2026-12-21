import Foundation

enum MagicKeyRoundSevenAppCatalogData {
    static let rows: [(api: String, key: String, chinese: String, translations: [String: String])] = [
        (api: "pressCharacter", key: "Type a symbol…", chinese: "输入一个符号…", translations: ["zh-Hant": "輸入一個符號…", "de": "Symbol tippen …", "es": "Escribe un símbolo…", "fr": "Tapez un symbole…", "ja": "記号を入力…", "ko": "기호를 입력하세요…", "pt-BR": "Digite um símbolo…"]),
        (api: "pressRecording", key: "Press up to two keys…", chinese: "按下组合键（最多两个键）…", translations: ["zh-Hant": "按下組合鍵（最多兩個鍵）…", "de": "Bis zu zwei Tasten drücken …", "es": "Pulsa hasta dos teclas…", "fr": "Appuyez sur deux touches au plus…", "ja": "キーを2つまで押してください…", "ko": "키를 두 개까지 누르세요…", "pt-BR": "Pressione até duas teclas…"]),
        (api: "recommended", key: "Recommended", chinese: "推荐", translations: ["zh-Hant": "推薦", "de": "Empfohlen", "es": "Recomendada", "fr": "Recommandée", "ja": "おすすめ", "ko": "추천", "pt-BR": "Recomendada"]),
        (api: "footer", key: "A key combination works anywhere.", chinese: "组合键在哪里都能用。", translations: ["zh-Hant": "組合鍵在哪裡都能用。", "de": "Eine Tastenkombination funktioniert überall.", "es": "Una combinación de teclas funciona en cualquier sitio.", "fr": "Une combinaison de touches fonctionne partout.", "ja": "キーの組み合わせはどこでも使えます。", "ko": "키 조합은 어디서든 쓸 수 있습니다.", "pt-BR": "Uma combinação de teclas funciona em qualquer lugar."]),
        (api: "tryAnother", key: "Pick another", chinese: "换一个", translations: ["zh-Hant": "換一個", "de": "Andere wählen", "es": "Elegir otra", "fr": "En choisir une autre", "ja": "別のにする", "ko": "다른 것 선택", "pt-BR": "Escolher outra"]),
        (api: "useAnyway", key: "Use anyway", chinese: "仍然使用", translations: ["zh-Hant": "仍然使用", "de": "Trotzdem verwenden", "es": "Usar igualmente", "fr": "Utiliser quand même", "ja": "このまま使う", "ko": "그래도 사용", "pt-BR": "Usar mesmo assim"]),
        (api: "noneChoice", key: "None", chinese: "无", translations: ["zh-Hant": "無", "de": "Keins", "es": "Ninguno", "fr": "Aucun", "ja": "なし", "ko": "없음", "pt-BR": "Nenhum"]),
        (api: "Spotlight (id 64)", key: "Spotlight", chinese: "聚焦", translations: ["zh-Hant": "聚焦", "de": "Spotlight", "es": "Spotlight", "fr": "Spotlight", "ja": "Spotlight", "ko": "Spotlight", "pt-BR": "Spotlight"]),
    ]
}
