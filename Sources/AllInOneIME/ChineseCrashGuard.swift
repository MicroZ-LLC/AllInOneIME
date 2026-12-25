import AllInOneIMECore
import AllInOneIMERime
import Foundation

enum ChineseCrashGuard {
    static let workedAfter: TimeInterval = 10

    private static let recordKey = "chineseStartRecord"
    private static let starts = EngineStartGuard(
        load: { UserDefaults.standard.data(forKey: recordKey) },
        save: { record in
            UserDefaults.standard.set(record, forKey: recordKey)
            UserDefaults.standard.synchronize()
        })

    @MainActor
    static func watchStarts() {
        RimeStartup.crashGuard = RimeStartup.CrashGuard(begin: begin, failed: { starts.endedOnPurpose() })
    }

    static func workedSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + workedAfter) { starts.worked() }
    }

    static func endBeforeExit() {
        starts.endedOnPurpose()
        RimeService.shutDownBeforeExit()
    }

    @MainActor
    private static func begin(pack: String, askedByUser: Bool) -> EngineStartGuard.Start {
        let start = starts.begin(identity: "\(AppVersion.string)|\(pack)", askedByUser: askedByUser)
        switch start {
        case .normal:
            return start
        case .rebuilding:
            log.error("the last starts of Chinese input ended in a crash: building its dictionaries again")
            removeBuiltDictionaries()
        case .skipped:
            log.fault("Chinese input crashed at start again and again: off for now")
            LanguagePackManager.shared.turnedOff(.chinesePinyin, why: offText)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                AllInOneIMEInputController.showLooseNotice(offText, long: true)
            }
        }
        DispatchQueue.main.async { UpdateController.shared.checkAfterCrashes() }
        return start
    }

    private static var offText: String {
        tr("AllInOneIME 连续几次一启动就崩溃，中文输入已暂时停用，其他语言照常输入。更新 AllInOneIME，或在 设置 → 常用 里点「重试」。",
           "AllInOneIME crashed at start several times in a row, so Chinese input is off for now; other languages still work. Update AllInOneIME, or click Retry in Settings → Common.")
    }

    private static func removeBuiltDictionaries() {
        let built = RimeDirectories.user.appendingPathComponent("build", isDirectory: true)
        guard FileManager.default.fileExists(atPath: built.path) else { return }
        do { try FileManager.default.removeItem(at: built) } catch {
            log.error("the built dictionaries not removed: \(String(describing: error), privacy: .public)")
        }
    }
}

extension UpdateController {
    func checkAfterCrashes() {
        guard checksInBackground, LiveConfig.current.checkForUpdates else { return }
        check(userInitiated: false)
    }
}
