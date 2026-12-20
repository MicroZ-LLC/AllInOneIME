import Foundation
import Testing

struct EnglishWordsWriterTests {
    @Test func whatWasLearnedIsDrainedBeforeTheInputMethodEnds() throws {
        let main = try InputMenuWritesTests.source("main.swift")
        let terminate = try #require(InputMenuWritesTests.body(of: "applicationShouldTerminate", in: main))
        #expect(terminate.contains("finishQuit"))
        let finish = try #require(InputMenuWritesTests.body(of: "finishQuit", in: main))
        #expect(finish.contains("SessionServices.englishWordsWriter.drain(within:"))
        let signal = try #require(main.range(of: "source.setEventHandler {").map { main[$0.upperBound...] })
        let handler = try #require(signal.range(of: "return source").map { signal[..<$0.lowerBound] })
        #expect(handler.contains("finishQuit"), "\(handler)")
    }

    @Test func whatCouldntBeWrittenIsTriedAgainOnceTheFileParses() throws {
        let live = try InputMenuWritesTests.source("LiveSettings.swift")
        let read = try #require(live.range(of: "static var currentIfValid: Config? {").map { live[$0.upperBound...] })
        let body = try #require(read.range(of: "\n    }\n").map { read[..<$0.lowerBound] })
        #expect(body.contains("if config != nil { parsedAnew() }"), "\(body)")
        let server = try #require(InputMenuWritesTests.body(of: "runServer", in: try InputMenuWritesTests.source("main.swift")))
        #expect(server.contains("LiveConfig.parsedAnew = { SessionServices.englishWordsWriter.retry() }"))
    }
}
