import AllInOneIMECore
import SwiftUI

struct ChineseTypingRows: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        typingWayRow
        if model.config.typedPinyin.isShuangpin { shuangpinSchemeRow }
        chineseCharactersRow
        if model.config.typedPinyin.isPinyin { shapeCodeRow }
    }

    private var typingWayRow: some View {
        BlockPicker(selection: Binding(get: { TypingWay(model.config.typedPinyin) }, set: { model.setTypingWay($0) })) {
            ForEach(TypingWay.allCases, id: \.self) { way in
                Text(way.name(in: UIText.language)).tag(way)
            }
        } label: {
            titled(.pinyinScheme)
        }
        .pickerStyle(.menu)
        .settingsRow(.pinyinScheme, shown: model.spot)
    }

    private var shuangpinSchemeRow: some View {
        BlockPicker(selection: Binding(get: { model.config.typedPinyin }, set: { model.setPinyinScheme($0) })) {
            ForEach(PinyinScheme.shuangpin, id: \.self) { scheme in
                Text(scheme.shuangpinName(in: UIText.language)).tag(scheme)
            }
        } label: {
            Text(tr("双拼方案", "Shuangpin scheme"))
        }
        .pickerStyle(.menu)
    }

    private var shapeCodeRow: some View {
        BlockPicker(selection: Binding(get: { model.config.typedShapeCode }, set: { model.setShapeCode($0) })) {
            Text(UIText.shapeCodeOff).tag(ShapeCode?.none)
            ForEach(ShapeCode.allCases, id: \.self) { code in
                Text(code.name(in: UIText.language)).tag(ShapeCode?.some(code))
            }
        } label: {
            explained(UIText.shapeCodeLabel, UIText.shapeCodeHelp)
        }
        .pickerStyle(.menu)
    }

    private var chineseCharactersRow: some View {
        BlockPicker(selection: Binding(get: { model.config.typedChinese }, set: { model.setChineseCharacters($0) })) {
            ForEach(ChineseCharacters.allCases, id: \.self) { characters in
                Text(characters.name(in: UIText.language)).tag(characters)
            }
        } label: {
            titled(.chineseCharacters)
        }
        .pickerStyle(.menu)
        .settingsRow(.chineseCharacters, shown: model.spot)
    }
}

extension SettingsModel {
    func setTypingWay(_ way: TypingWay) {
        guard way != store.typingWay else { return }
        store.setTypingWay(way)
        guard persists else { return }
        applyRime()
    }

    func setShapeCode(_ code: ShapeCode?) {
        guard code != config.typedShapeCode else { return }
        config.shapeCode = code?.rawValue
        store.save()
        guard persists else { return }
        applyRime()
    }
}
