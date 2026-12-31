import AllInOneIMECore
import AllInOneIMERime
import Foundation
import os

enum RimeFuzzy {
    static let written = ChineseCharacters.Written()
    static var writtenScheme: PinyinScheme?
    static var writtenShapeCode: ShapeCode?

    @discardableResult
    static func write(_ ids: [String], characters: ChineseCharacters, scheme: PinyinScheme,
                      shapeCode: ShapeCode?) -> FuzzyPinyin.Outcome? {
        schemaListWritten = false
        guard let shared = RimeDirectories.shared else { return nil }
        defer {
            written.wrote(characters)
            writtenScheme = scheme
            writtenShapeCode = shapeCode
        }
        schemaListWritten = writeSchemaList(scheme, sharedData: shared)
        do {
            let outcome = try FuzzyPinyin.apply(ids, characters: characters, scheme: scheme, shapeCode: shapeCode,
                                                schema: shared.appendingPathComponent("rime_ice.schema.yaml"), userDir: RimeDirectories.user)
            if outcome == .userFile { log.notice("fuzzy pinyin not applied: the Rime folder has the user's own \(FuzzyPinyin.fileName, privacy: .public)") }
            return outcome
        } catch {
            log.error("could not write the fuzzy pinyin patch: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private(set) static var schemaListWritten = false

    private static func writeSchemaList(_ scheme: PinyinScheme, sharedData: URL) -> Bool {
        do {
            switch try PinyinScheme.applySchemaList(scheme, userDir: RimeDirectories.user, sharedData: sharedData) {
            case .written: return true
            case .unchanged: return false
            case .userFile:
                log.notice("the schemas deployed are the user's own default.custom.yaml's: \(scheme.rawValue, privacy: .public) types only if it lists it")
                return false
            }
        } catch {
            log.error("could not write the schema list: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    @discardableResult
    static func apply(_ ids: [String], characters: ChineseCharacters, scheme: PinyinScheme,
                      shapeCode: ShapeCode?) -> FuzzyPinyin.Outcome? {
        let outcome = write(ids, characters: characters, scheme: scheme, shapeCode: shapeCode)
        if outcome == .written || outcome == .removed || schemaListWritten { RimeService.shared.redeploy() }
        return outcome
    }

    @MainActor
    static func follow(_ config: Config?) {
        guard let config, Config.selfTestURL == nil, RimeService.shared.isStarted else { return }
        LanguagePackManager.shared.downloadWhatChineseLacks(for: config)
        let characters = written.changed(config)
        let scheme = config.typedPinyin, shapeCode = config.typedShapeCode
        guard characters != nil || scheme != writtenScheme || shapeCode != writtenShapeCode else { return }
        if let characters {
            log.notice("the system's languages changed the characters Chinese is typed in: \(characters.rawValue, privacy: .public)")
        }
        if scheme != writtenScheme { log.notice("pinyin is typed another way: \(scheme.rawValue, privacy: .public)") }
        if shapeCode != writtenShapeCode { log.notice("shape codes: \(shapeCode?.rawValue ?? "off", privacy: .public)") }
        apply(config.fuzzyPinyin, characters: characters ?? config.typedChinese, scheme: scheme, shapeCode: shapeCode)
    }
}
