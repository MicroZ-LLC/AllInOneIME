import AllInOneIMETestSupport
import Foundation
import Testing

struct ExternalAppRunningHelpersTests {
    static let told = """
        none: chromium false electron false webView false
        renderer: chromium true electron true webView false
        framework: chromium true electron false webView false
        webview: chromium true electron false webView true
        gpu: chromium false electron false webView false
        listings 0
        """

    @Test func anAppOnAnExternalDiskIsToldByTheHelpersItReallyRuns() throws {
        let folder = TestScratch.temporary("running-helpers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let main = folder.appendingPathComponent("main.swift")
        try Self.program.write(to: main, atomically: true, encoding: .utf8)
        let executable = folder.appendingPathComponent("parent")
        let built = try SourceCompiler.compile(repository: PinyinLineRender.repository, sources: [main.path], executable: executable,
                                               timeout: 300)
        try #require(built.status == 0, "\(built.output)")
        let result = try PinyinLineRender.command(executable, [folder.path], timeout: 60)
        #expect(result.status == 0)
        #expect(result.output.trimmingCharacters(in: .whitespacesAndNewlines) == Self.told, "\(result.output)")
    }

    static let program = #"""
    import AllInOneIMEMac
    import AppKit

    guard CommandLine.arguments.count == 2 else {
        sleep(60)
        exit(0)
    }

    final class ThisProcessAsAnApp: NSRunningApplication {
        override var processIdentifier: pid_t { getpid() }
    }

    let lookup: @convention(block) (AnyObject, NSString) -> NSArray = { _, _ in [ThisProcessAsAnApp()] }
    let selector = NSSelectorFromString("runningApplicationsWithBundleIdentifier:")
    guard let method = class_getClassMethod(NSRunningApplication.self, selector) else { fatalError("no \(selector)") }
    method_setImplementation(method, imp_implementationWithBlock(lookup))

    var listings = 0
    let known = ChromiumApps.Known(now: { 1000 }, listFrameworks: { _ in
        listings += 1
        return []
    }, locate: { _ in URL(fileURLWithPath: "/dev/App.app") })

    func tell(_ name: String) {
        let id = "com.example.helpers.\(name)"
        print("\(name): chromium \(known.isChromium(id)) electron \(known.isElectron(id)) webView \(known.isWebViewHost(id))")
    }

    func path(of process: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(process, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : ""
    }

    struct HelperCase {
        let name: String
        let executable: URL

        init(_ name: String, helper: String) throws {
            self.name = name
            let app = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("\(name)/App.app/Contents/\(helper).app/Contents/MacOS")
            executable = app.appendingPathComponent((helper as NSString).lastPathComponent)
            try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]), to: executable)
        }

        func tellWhileRunning() throws {
            let process = Process()
            process.executableURL = executable
            try process.run()
            let limit = Date().addingTimeInterval(10)
            while !path(of: process.processIdentifier).hasSuffix(executable.lastPathComponent), Date() < limit { usleep(10_000) }
            tell(name)
            process.terminate()
            process.waitUntilExit()
        }
    }

    let allCopiedBeforeAnyRuns = [
        try HelperCase("renderer", helper: "Frameworks/App Helper (Renderer)"),
        try HelperCase("framework", helper: "Frameworks/App Framework.framework/Versions/1.2.3.4/Helpers/App Helper (Renderer)"),
        try HelperCase("webview", helper: "Helpers/App WebView"),
        try HelperCase("gpu", helper: "Frameworks/App Helper (GPU)"),
    ]

    tell("none")
    for helper in allCopiedBeforeAnyRuns { try helper.tellWhileRunning() }
    print("listings \(listings)")
    """#
}
