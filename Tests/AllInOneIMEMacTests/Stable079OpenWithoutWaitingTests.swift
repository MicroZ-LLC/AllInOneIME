import AllInOneIMEMac
import AppKit
import Foundation
import ObjectiveC
import Testing

struct Stable079OpenWithoutWaitingTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test(arguments: ["Sources/AllInOneIME", "Sources/AllInOneIMEMac"])
    func noSourceOpensALinkOrAFolderAndWaits(_ folder: String) throws {
        let directory = Self.root.appendingPathComponent(folder)
        let paths = try FileManager.default.subpathsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".swift") }.sorted()
        try #require(!paths.isEmpty, "no Swift files in \(directory.path)")
        let calls = try paths.flatMap { path in
            let code = try String(contentsOf: directory.appendingPathComponent(path), encoding: .utf8)
            return try Stable079SynchronousOpens.lines(in: code).map { "\(folder)/\(path):\($0)" }
        }
        #expect(calls.isEmpty, "NSWorkspace's open(_:) waits for Launch Services on the thread that calls it:\n\(calls.joined(separator: "\n"))")
    }

    @Test(arguments: [
        ("NSWorkspace.shared.open(url)", [1]),
        ("let done = NSWorkspace.shared\n    .open(url)", [2]),
        ("NSWorkspace.shared.open(\n    page(for: url)\n)", [1]),
        ("openURL: NSWorkspace.shared.open,", [1]),
        ("let workspace = NSWorkspace.shared\nworkspace.open(url)", [2]),
        ("func show(in workspace: NSWorkspace) {\n    workspace.open(url)\n}", [2]),
        ("extension NSWorkspace {\n    func show(_ url: URL) { open(url) }\n}", [2]),
        ("NSWorkspace.shared.open(url, configuration: .init())", []),
        ("NSWorkspace.shared.open([url], withApplicationAt: app, configuration: .init()) { _, _ in }", []),
        ("extension NSWorkspace {\n    func open(later url: URL) { open(url, configuration: .init()) }\n}", []),
        ("NSWorkspace.shared.openWithoutWaiting(url)", []),
        ("let center = NSWorkspace.shared.notificationCenter\ncenter.open(url)", []),
        ("panel.open(note)", []),
    ])
    func theScanTellsACallThatWaits(_ code: String, _ lines: [Int]) throws {
        #expect(try Stable079SynchronousOpens.lines(in: code) == lines, "\(code)")
    }

    @Test func openingALinkAsksLaunchServicesWithoutHoldingTheMainThread() async throws {
        let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            Stable079LaunchServices.standIn()
            await MainActor.run { FileOpenPolicy.open("https://example.com/stable079") }
        }
        let output = String(decoding: result?.standardOutputContent ?? [], as: UTF8.self)
        let asked = output.split(separator: "\n").filter { $0.hasPrefix("ASKED ") }
        #expect(asked == ["ASKED without waiting: https://example.com/stable079"], "\(output)")
    }
}

enum Stable079SynchronousOpens {
    static func lines(in code: String) throws -> [Int] {
        let receivers = try ["NSWorkspace\\s*\\.\\s*shared"] + workspaceNames(in: code).map { "(?<![\\w.])" + $0 }
        var found = try receivers.flatMap { try waiting(#"\#($0)\s*\.\s*(open)\b"#, in: code[...]) }
        for body in try extensions(in: code) {
            found += try waiting(#"(?<![\w.])(?<!func )(?:self\s*\.\s*)?(open)(?=\s*\()"#, in: body)
        }
        return Set(found).sorted().map { index in code[..<index].count(where: { $0 == "\n" }) + 1 }
    }

    private static func waiting(_ pattern: String, in code: Substring) throws -> [String.Index] {
        try matches(pattern, in: code).filter { name in
            let rest = code[name.upperBound...].drop { $0.isWhitespace }
            guard rest.first == "(" else { return true }
            return !enclosed(rest, by: "(", ")").contains("configuration:")
        }.map(\.lowerBound)
    }

    private static func workspaceNames(in code: String) throws -> [String] {
        try matches(#"\b(\w+)\s*(?::\s*NSWorkspace|=\s*NSWorkspace\s*\.\s*shared)\b(?!\s*\.)"#, in: code[...]).map { String(code[$0]) }
    }

    private static func extensions(in code: String) throws -> [Substring] {
        try matches(#"\b(extension)\s+NSWorkspace\b[^{]*\{"#, in: code[...]).map { start in
            enclosed(code[start.lowerBound...].drop { $0 != "{" }, by: "{", "}")
        }
    }

    private static func enclosed(_ code: Substring, by open: Character, _ close: Character) -> Substring {
        var depth = 0
        for index in code.indices {
            if code[index] == open { depth += 1 }
            if code[index] == close { depth -= 1 }
            if depth == 0 { return code[...index] }
        }
        return code
    }

    private static func matches(_ pattern: String, in code: Substring) throws -> [Range<String.Index>] {
        let whole = code.base
        return try NSRegularExpression(pattern: pattern).matches(in: whole, range: NSRange(code.startIndex..<code.endIndex, in: whole))
            .compactMap { Range($0.range(at: 1), in: whole) }
    }
}

enum Stable079LaunchServices {
    static func standIn() {
        let waits: @convention(block) (AnyObject, NSURL) -> Bool = { _, url in
            told(Thread.isMainThread ? "the main thread waits" : "another thread waits", url)
            return true
        }
        let asks: @convention(block) (AnyObject, NSURL, AnyObject, AnyObject?) -> Void = { _, url, _, _ in told("without waiting", url) }
        replace("openURL:", with: imp_implementationWithBlock(waits))
        replace("openURL:configuration:completionHandler:", with: imp_implementationWithBlock(asks))
    }

    private static func told(_ how: String, _ url: NSURL) {
        print("ASKED \(how): \(url.absoluteString ?? "")")
        fflush(stdout)
    }

    private static func replace(_ selector: String, with implementation: IMP) {
        guard let method = class_getInstanceMethod(NSWorkspace.self, NSSelectorFromString(selector)) else {
            print("NSWorkspace has no \(selector)")
            exit(3)
        }
        method_setImplementation(method, implementation)
    }
}
