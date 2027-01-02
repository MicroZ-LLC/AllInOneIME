import AllInOneIMECore
import Foundation
import os

public enum SpeechFailure: Error, InterfaceDescribedError {
    case ended, refused, noMicrophone

    public var interfaceDescription: String? {
        switch self {
        case .ended, .refused: tr("没听出来，再说一次", "That wasn't recognized. Say it again")
        case .noMicrophone: tr("没有可用的麦克风", "No microphone available")
        }
    }
}

public final class SpeechHelper: @unchecked Sendable {
    public static let shared = SpeechHelper(
        program: { try SpeechModel().checkedEngine() }, arguments: [SpeechModel().writerPath, SpeechModel().listenerPath])
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "speech")

    public static var runsHere: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    private enum Request: UInt32 { case words = 1, audio }
    private enum Reply: UInt32 { case ready, text, failed }

    private struct Running {
        let process: Process
        let input: FileHandle
        let output: FileHandle
        var words = ""
    }

    private let queue = DispatchQueue(label: "com.allinoneime.inputmethod.speech-helper", qos: .userInitiated)
    private let watch = DispatchQueue(label: "com.allinoneime.inputmethod.speech-helper-watch")
    private let program: @Sendable () throws -> URL
    private let arguments: [String]
    private let answerLimit: TimeInterval
    private let idleLimit: TimeInterval
    private var running: Running?
    private var uses = 0

    public init(program: @escaping @Sendable () throws -> URL, arguments: [String], answerLimit: TimeInterval = 20, idleLimit: TimeInterval = 120) {
        (self.program, self.arguments, self.answerLimit, self.idleLimit) = (program, arguments, answerLimit, idleLimit)
    }

    public func warmUp() {
        queue.async { [self] in
            do { _ = try started() } catch { Self.log.error("the speech helper didn't start: \(String(describing: error), privacy: .public)") }
            stopWhenIdle()
        }
    }

    public func recognize(_ samples: [Float], words: String) async throws -> String {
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
            guard kind == .text else { throw SpeechFailure.refused }
            return text
        } catch SpeechFailure.refused {
            throw SpeechFailure.refused
        } catch {
            stop()
            Self.log.error("the speech helper ended: \(String(describing: error), privacy: .public)")
            throw SpeechFailure.ended
        }
    }

    private func started() throws -> Running {
        if let running, running.process.isRunning { return running }
        stop()
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = try program()
        process.arguments = arguments
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let helper = Running(process: process, input: input.fileHandleForWriting, output: output.fileHandleForReading)
        running = helper
        guard try reply(from: helper).0 == .ready else {
            stop()
            throw SpeechFailure.refused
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
        watch.asyncAfter(deadline: .now() + answerLimit, execute: late)
        defer { late.cancel() }
        let head = try read(8, from: helper)
        let numbers = head.withUnsafeBytes { bytes in
            [0, 4].map { UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self)) }
        }
        guard let kind = Reply(rawValue: numbers[0]) else { throw SpeechFailure.ended }
        return (kind, String(decoding: try read(Int(numbers[1]), from: helper), as: UTF8.self))
    }

    private func read(_ count: Int, from helper: Running) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let more = try helper.output.read(upToCount: count - data.count), !more.isEmpty else { throw SpeechFailure.ended }
            data.append(more)
        }
        return data
    }

    private func stopWhenIdle() {
        uses += 1
        let use = uses
        queue.asyncAfter(deadline: .now() + idleLimit) { [self] in if use == uses { stop() } }
    }

    private func stop() {
        guard let helper = running else { return }
        running = nil
        try? helper.input.close()
        if helper.process.isRunning { helper.process.terminate() }
    }
}
