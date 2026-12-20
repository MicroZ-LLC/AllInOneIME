import Foundation
import Testing

@Suite(.serialized)
struct Issue198Tests {
    static let repository = StartWindowChild.repository

    @Test func prefilledTriggerIsTypedNotPreset() throws {
        let report = try Self.ask(["tf\t@\t<none>", "tf\t~\t<none>"])
        for trigger in ["@", "~"] {
            #expect(report.values["TF\t\(trigger)\t<none>\tpreset"] == "", "preset for \(trigger): \(report)")
            #expect(report.values["TF\t\(trigger)\t<none>\ttyped"] == trigger, "typed for \(trigger): \(report)")
        }
    }

    @Test func exampleClickIsTypedNotPreset() throws {
        let examples = ["200*15%", "明天下午三点开会", "safari"]
        let report = try Self.ask(examples.map { "tf\t@\t" + $0 })
        for example in examples {
            #expect(report.values["TF\t@\t\(example)\tpreset"] == "", "preset for \(example): \(report)")
            #expect(report.values["TF\t@\t\(example)\ttyped"] == "@" + example, "typed for \(example): \(report)")
        }
    }

    @Test func onlyStepFourLosesItsDefaultAction() throws {
        let report = try Self.ask(["da"])
        #expect(report.values["DA\t1"] == "1", "\(report)")
        #expect(report.values["DA\t2"] == "1", "\(report)")
        #expect(report.values["DA\t3"] == "1", "\(report)")
        #expect(report.values["DA\t4"] == "0", "\(report)")
    }

    @Test func doneInTryStepHasNoDefaultActionKey() throws {
        let view = try String(contentsOf: Self.repository.appendingPathComponent("Sources/AllInOneIME/StartView.swift"),
                              encoding: .utf8)
        let start = try #require(view.range(of: "private var tryStep"), "StartView has no tryStep")
        let body = String(view[start.lowerBound...])
        let done = try #require(body.range(of: "\"Done\""), "tryStep has no Done button")
        let line = body[done.lowerBound...].prefix { $0 != "\n" }
        #expect(!line.contains("defaultAction"), "step 4's Done still has the default action: \(line)")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func ask(_ arguments: [String]) throws -> (values: [String: String], description: String) {
        let executable = try compiled.get()
        let result = try StartChildProcess.run(executable, arguments, timeout: 60)
        let text = "(exit \(result.status)):\n\(result.output)"
        if result.status != 0 { throw StartWindowChild.Failure(description: "the child failed " + text) }
        return (StartChildProcess.values(result.output), text)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("issue198-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else {
            throw StartWindowChild.Failure(description: "main.swift: no dispatch line")
        }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("issue198")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            throw StartWindowChild.Failure(description: "compiling Sources/AllInOneIME with the #198 contract:\n\(swift.output)")
        }
        return executable
    }

    static let harness = #"""

MainActor.assumeIsolated {
    for argument in arguments {
        let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        if parts.first == "tf", parts.count == 3 {
            let field = StartModel.tryField(trigger: parts[1], example: parts[2] == "<none>" ? nil : parts[2])
            print("TF\t\(parts[1])\t\(parts[2])\tpreset\t\(field.preset)")
            print("TF\t\(parts[1])\t\(parts[2])\ttyped\t\(field.typed)")
        } else if parts.first == "da" {
            for step in 1...4 { print("DA\t\(step)\t\(StartModel.hasDefaultAction(step: step) ? 1 : 0)") }
        }
    }
    fflush(stdout)
}
exit(0)
"""#
}
