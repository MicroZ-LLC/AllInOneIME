import AllInOneIMECore
import Foundation

final class SpeechHelper: @unchecked Sendable {
    static let shared = SpeechHelper()
    static let program = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/AllInOneIMESpeech")
    static let idleLimit: TimeInterval = 120
    static let answerLimit: TimeInterval = 20

    static var isBuiltIn: Bool {
        #if arch(arm64)
        return FileManager.default.isExecutableFile(atPath: program.path)
        #else
        return false
        #endif
    }

    private enum Request: UInt32 { case words = 1, audio }
    private enum Reply: UInt32 { case ready, text, failed }
    enum Failure: Error, InterfaceDescribedError {
        case ended, refused

        var interfaceDescription: String? { tr("没听出来，再说一次", "That wasn't recognized. Say it again") }
    }

    private struct Running {
        let process: Process
        let input: FileHandle
        let output: FileHandle
        var words = ""
    }

    private let queue = DispatchQueue(label: "com.allinoneime.inputmethod.speech-helper", qos: .userInitiated)
    private let watch = DispatchQueue(label: "com.allinoneime.inputmethod.speech-helper-watch")
    private var running: Running?
    private var uses = 0

    func warmUp() {
        queue.async { [self] in
            do { _ = try started() } catch { log.error("the speech helper didn't start: \(String(describing: error), privacy: .public)") }
            stopWhenIdle()
        }
    }

    func recognize(_ samples: [Float], words: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                continuation.resume(with: Result { try answer(samples, words: words) })
                stopWhenIdle()
            }
        }
    }

    private func answer(_ samples: [Float], words: String) throws -> String {
        do {
            var helper = try started()
            if helper.words != words {
                try send(.words, Data(words.utf8), to: helper)
                helper.words = words
                running = helper
            }
            try send(.audio, samples.withUnsafeBytes { Data($0) }, to: helper)
            let (kind, text) = try reply(from: helper)
            guard kind == .text else { throw Failure.refused }
            return text
        } catch {
            if case Failure.refused = error {} else { stop() }
            throw error
        }
    }

    private func started() throws -> Running {
        if let running, running.process.isRunning { return running }
        stop()
        let model = SpeechModel()
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = Self.program
        process.arguments = [model.writerPath, model.listenerPath]
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        try process.run()
        let helper = Running(process: process, input: input.fileHandleForWriting, output: output.fileHandleForReading)
        running = helper
        guard try reply(from: helper).0 == .ready else {
            stop()
            throw Failure.refused
        }
        return helper
    }

    private func send(_ kind: Request, _ payload: Data, to helper: Running) throws {
        var message = Data()
        for number in [kind.rawValue, UInt32(payload.count)] { withUnsafeBytes(of: number.littleEndian) { message.append(contentsOf: $0) } }
        try helper.input.write(contentsOf: message + payload)
    }

    private func reply(from helper: Running) throws -> (Reply, String) {
        let late = DispatchWorkItem { helper.process.terminate() }
        watch.asyncAfter(deadline: .now() + Self.answerLimit, execute: late)
        defer { late.cancel() }
        let head = try read(8, from: helper)
        let numbers = head.withUnsafeBytes { bytes in
            [0, 4].map { UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self)) }
        }
        guard let kind = Reply(rawValue: numbers[0]) else { throw Failure.ended }
        return (kind, String(decoding: try read(Int(numbers[1]), from: helper), as: UTF8.self))
    }

    private func read(_ count: Int, from helper: Running) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let more = try helper.output.read(upToCount: count - data.count), !more.isEmpty else { throw Failure.ended }
            data.append(more)
        }
        return data
    }

    private func stopWhenIdle() {
        uses += 1
        let use = uses
        queue.asyncAfter(deadline: .now() + Self.idleLimit) { [self] in if use == uses { stop() } }
    }

    private func stop() {
        guard let helper = running else { return }
        running = nil
        try? helper.input.close()
        if helper.process.isRunning { helper.process.terminate() }
    }
}
