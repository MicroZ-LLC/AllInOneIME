import AllInOneIMECore
import AllInOneIMERime
import Foundation

@MainActor
enum PackTrial {
    static let limit: TimeInterval = 300
    static let pause: TimeInterval = 0.2

    static func types() async -> Bool {
        guard !RimeStartup.isOff else { return false }
        let started = ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime - started < limit {
            let scheme = LiveConfig.currentIfValid?.typedPinyin ?? .full
            if RimeService.shared.isReady, let answer = RimeService.shared.types(scheme) {
                log.notice(
                    "the Chinese pack on trial: \(answer ? "it types" : "it does not type", privacy: .public) (\(scheme.rawValue, privacy: .public))"
                )
                return answer
            }
            await wait()
        }
        log.error("the Chinese pack on trial: Rime was not ready after \(Int(limit)) s")
        return false
    }

    private static func wait() async {
        await withCheckedContinuation { waited in
            DispatchQueue.main.asyncAfter(deadline: .now() + pause) { waited.resume() }
        }
    }
}
