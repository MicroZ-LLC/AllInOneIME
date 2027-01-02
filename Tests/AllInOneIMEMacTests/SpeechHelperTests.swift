import AllInOneIMECore
import AllInOneIMEMac
import AVFoundation
import Foundation
import Testing

struct SpeechHelperTests {
    private static let echo = #"""
        binmode STDIN; binmode STDOUT; $| = 1; print pack("VV", 0, 0); my $words = "";
        while (read(STDIN, my $head, 8) == 8) {
            my ($kind, $size) = unpack("VV", $head); my $body = ""; read(STDIN, $body, $size) if $size;
            if ($kind == 1) { $words = $body; next }
            my $text = "$words " . ($size / 4); print pack("VV", 1, length $text), $text;
        }
        """#
    private static let silent = #"binmode STDOUT; $| = 1; print pack("VV", 0, 0); sleep 30;"#

    private func helper(_ script: String, answerLimit: TimeInterval = 20, idleLimit: TimeInterval = 120) -> SpeechHelper {
        SpeechHelper(program: { URL(fileURLWithPath: "/usr/bin/perl") }, arguments: ["-e", script],
                     answerLimit: answerLimit, idleLimit: idleLimit)
    }

    @Test func theHelperHearsTheWordsAndTheAudio() async throws {
        let helper = helper(Self.echo)
        #expect(try await helper.recognize([0, 0, 0], words: "Rime 欧阳靖") == "Rime 欧阳靖 3")
        #expect(try await helper.recognize([Float](repeating: 0, count: 100_000), words: "") == " 100000")
    }

    @Test func anIdleHelperIsStoppedAndStartsAgain() async throws {
        let helper = helper(Self.echo, idleLimit: 0.05)
        #expect(try await helper.recognize([0], words: "a") == "a 1")
        try await Task.sleep(for: .seconds(0.5))
        #expect(try await helper.recognize([0, 0], words: "a") == "a 2")
    }

    @Test func aHelperThatDoesNotAnswerIsStopped() async {
        let started = Date()
        await #expect(throws: (any Error).self) { try await helper(Self.silent, answerLimit: 0.5).recognize([0], words: "") }
        #expect(Date().timeIntervalSince(started) < 15)
    }

    @Test func aHelperThatBreaksOffIsSaidInPlainWords() async {
        let deaf = #"binmode STDOUT; $| = 1; close STDIN; print pack("VV", 0, 0); sleep 30;"#
        await #expect(throws: SpeechFailure.ended) { try await helper(deaf).recognize([0], words: "a") }
    }

    @Test func aHelperThatDoesNotStartFails() async {
        await #expect(throws: (any Error).self) { try await helper("exit 1").recognize([0], words: "") }
        let missing = SpeechHelper(program: { URL(fileURLWithPath: "/nowhere/helper") }, arguments: [])
        await #expect(throws: (any Error).self) { try await missing.recognize([0], words: "") }
    }

    @Test func aRecordingIsHeardToItsEnd() async throws {
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: clip) }
        try Self.write(seconds: 2, to: clip)
        let heard = await SpeechRun.hear(clip, words: "Rime", helper: helper(Self.echo), seconds: 2, rest: 5)
        let samples = try #require(Int(try heard.text.get().split(separator: " ").last ?? ""))
        #expect(abs(samples - 32_000) < 800)
    }

    @Test func withTheTrialOffNothingIsEvenLookedFor() {
        var looked = 0
        let ready = { () -> Bool in
            looked += 1
            return true
        }
        var settings = Config.default
        #expect(Language.allCases.allSatisfy { !ModelDictation.isChosen($0, settings, isReady: ready) } && looked == 0)
        settings.setTrial(.voiceModel, on: true)
        #expect(ModelDictation.isChosen(.chinese, settings, isReady: ready) && looked == 1)
        #expect(!ModelDictation.isChosen(.chinese, settings, isReady: { false }))
    }

    private static func write(seconds: Double, to url: URL) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let count = AVAudioFrameCount(seconds * 48_000)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        buffer.frameLength = count
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<Int(count) { samples[index] = sin(Float(index) * 0.05) * 0.3 }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    }
}

enum SpeechRun {
    struct Heard: Sendable {
        var text: Result<String, Error>
        var firstText: TimeInterval?
        var wait: TimeInterval
    }

    @MainActor
    private final class Watch {
        var firstText: Date?
    }

    @MainActor
    static func hear(_ clip: URL, words: String, helper: SpeechHelper, seconds: Double, rest: Double = 0.3) async -> Heard {
        let watch = Watch(), started = Date()
        let stopAt = started.addingTimeInterval(seconds + rest)
        let text: Result<String, Error> = await withCheckedContinuation { continuation in
            let session = ModelDictation(
                id: 1, words: words, helper: helper, onLevel: { _ in },
                onText: { text in if watch.firstText == nil, !text.isEmpty { watch.firstText = Date() } },
                onFinish: { continuation.resume(returning: $0) })
            session.start(source: .file(clip, speed: 1))
            Task {
                try? await Task.sleep(for: .seconds(stopAt.timeIntervalSinceNow))
                session.stop()
            }
        }
        return Heard(text: text, firstText: watch.firstText?.timeIntervalSince(started), wait: Date().timeIntervalSince(stopAt))
    }
}

private let live = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: live["ALLINONEIME_SPEECH_LIVE"] == "1"))
struct SpeechModelLiveTests {
    @Test func theModelHearsTheRecordings() async throws {
        let program = try #require(live["ALLINONEIME_SPEECH_HELPER"]), clips = try #require(live["ALLINONEIME_SPEECH_CLIPS"])
        let models = URL(fileURLWithPath: try #require(live["ALLINONEIME_SPEECH_MODELS"]))
        let names = [SpeechModel().writerPath, SpeechModel().listenerPath].map { ($0 as NSString).lastPathComponent }
        let helper = SpeechHelper(program: { URL(fileURLWithPath: program) }, arguments: names.map { models.appendingPathComponent($0).path })
        for name in try FileManager.default.contentsOfDirectory(atPath: clips).sorted() where name.hasSuffix(".wav") {
            let clip = URL(fileURLWithPath: clips).appendingPathComponent(name)
            let file = try AVAudioFile(forReading: clip)
            let seconds = Double(file.length) / file.processingFormat.sampleRate
            let heard = await SpeechRun.hear(clip, words: live["ALLINONEIME_SPEECH_WORDS"] ?? "", helper: helper, seconds: seconds)
            let text = try heard.text.get()
            print(String(format: "%@ | %.1f s | first %.2f | wait %.2f | %@", name, seconds, heard.firstText ?? -1, heard.wait, text))
            #expect(!text.isEmpty)
        }
    }
}
