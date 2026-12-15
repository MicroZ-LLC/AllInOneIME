import Foundation
import Testing

/// Voice input started and stopped AVAudioEngine on the main thread (`DictationSession.startMicrophone`/`stopAudio`,
/// F4): with a Bluetooth microphone switched to, `engine.start()` and `stop()` take seconds. Every call on the engine
/// (its input node, the tap put on and taken off, prepare, start, stop) runs on `DictationSession.audioQueue`, a serial
/// queue of its own. Read from the input method's sources (its executable target can't be linked into a test).
struct AuditCVoiceAudioQueueTests {
    @Test func theEngineIsOnlyUsedOnTheAudioQueue() throws {
        let voice = try AuditCSource.code("Sources/AllInOneIME/VoiceInput.swift")
        #expect(voice.contains("audioQueue"), "DictationSession has no audioQueue")
        #expect(!voice.contains("DispatchQueue.main.async(execute: teardown)"), "the engine stopped on the main thread")
        let mainTeardown = voice.split(separator: "\n").filter { $0.contains("Thread.isMainThread") && $0.contains("teardown") }
        #expect(mainTeardown.isEmpty, "the engine stopped on the main thread where it's called there: \(mainTeardown)")

        // Each call on the engine: in a block of the audio queue, or in a function called only there.
        let calls = try NSRegularExpression(pattern: #"\bengine\.(inputNode|installTap|removeTap|prepare|start|stop|reset|pause)\b"#)
        let found = calls.matches(in: voice, range: NSRange(voice.startIndex..., in: voice)).compactMap { Range($0.range, in: voice) }
        #expect(!found.isEmpty, "no call on the engine found")
        for call in found where !AuditCSource.isOn("audioQueue", call.lowerBound, in: voice) {
            let line = AuditCSource.line(at: call.lowerBound, in: voice)
            let function = try #require(Self.function(enclosing: call.lowerBound, in: voice), "\(line): in no function")
            let callers = AuditCSource.positions(of: "\(function)(", in: voice).filter {
                !voice[..<$0].hasSuffix("func ")
            }
            #expect(!callers.isEmpty, "\(line): in \(function), which nothing calls")
            for caller in callers {
                #expect(AuditCSource.isOn("audioQueue", caller, in: voice),
                        "\(line): in \(function), called off the audio queue: \(AuditCSource.line(at: caller, in: voice))")
            }
        }
    }

    /// The name of the innermost function whose body holds `position`.
    static func function(enclosing position: String.Index, in code: String) -> String? {
        let pattern = /func\s+(\w+)\s*[(<]/
        for opener in AuditCSource.openers(of: position, in: code).reversed() {
            if let match = opener.firstMatch(of: pattern) { return String(match.1) }
        }
        return nil
    }
}
