import Foundation

/// A crash of the input method as `CrashReports` read it from the report macOS wrote: when, what (the exception's type
/// and signal, "EXC_CRASH:SIGABRT"), and the stack it crashed on, the top first ("image symbol + offset", or "image +
/// 0xoffset" for a frame without a symbol): never the report's free text (an exception's reason), a path or an address.
public struct CrashReport: Sendable, Equatable {
    public var time: Date
    public var name: String?
    public var stack: [String]
}

/// The newest crash report macOS wrote for the input method (0.7.8's audit: a crash said nothing to `@reportissue`, which
/// runs in the next process): read at launch, off the main thread, into `RecentProblems`. A report is an .ips file in
/// `folder`, named after the process ("AllInOneIME-2026-12-13-101213.ips"): a line of JSON (its bug type, 309 for a
/// crash, and its time), then the report, one JSON object. The stack is the exception's backtrace where the report has
/// one (an Objective-C exception not caught: where it was raised), else the faulting thread's.
public enum CrashReports {
    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
    }

    /// The crash report of `process` in `folder` modified last; nil when there is none (or no folder). File reads: never
    /// on the main thread. At launch, defer reports modified before `modifiedSince` while a newer file may arrive.
    public static func newest(in folder: URL = folder, process: String = "AllInOneIME",
                              skipIncomplete: Bool = true, modifiedSince: Date = .distantPast) -> CrashReport? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        else { return nil }
        let reports = files.filter { $0.pathExtension == "ips" && $0.lastPathComponent.hasPrefix(process + "-") }
            .map { file in (file, (try? file.resourceValues(forKeys: keys))?.contentModificationDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
        for (file, modified) in reports where modified >= modifiedSince {
            // Read a copy: the writer may still truncate the file. Only decode the body of a crash.
            if let data = try? Data(contentsOf: file), let parts = split(data) {
                guard parts.header["bug_type"] as? String == "309" else { continue }
                if let report = parse(parts.header, body: parts.body) { return report }
            }
            if !skipIncomplete { return nil }
        }
        return nil
    }

    /// The crash `text` (an .ips file's) reports; nil when it isn't a crash report.
    public static func parse(_ text: String) -> CrashReport? {
        guard let parts = split(Data(text.utf8)), parts.header["bug_type"] as? String == "309" else { return nil }
        return parse(parts.header, body: parts.body)
    }

    private static func split(_ data: Data) -> (header: [String: Any], body: Data)? {
        guard let newline = data.firstIndex(of: 0x0A), let header = object(data[..<newline]) else { return nil }
        return (header, data[(newline + 1)...])
    }

    private static func parse(_ header: [String: Any], body data: Data) -> CrashReport? {
        guard let stamp = header["timestamp"] as? String, let time = date(stamp), let body = object(data) else { return nil }
        let exception = body["exception"] as? [String: Any]
        let name = (exception?["type"] as? String).map { type in
            (exception?["signal"] as? String).map { type + ":" + $0 } ?? type
        }
        let images = (body["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        let threads = body["threads"] as? [[String: Any]] ?? []
        let faulting = (body["faultingThread"] as? Int).flatMap { threads.indices.contains($0) ? threads[$0] : nil }
        let frames = body["lastExceptionBacktrace"] as? [[String: Any]] ?? faulting?["frames"] as? [[String: Any]] ?? []
        return CrashReport(time: time, name: name, stack: frames.map { frame($0, images: images) })
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// "2026-12-13 10:12:13.00 +0800" to the second (its fraction, of any length, left out).
    static func date(_ stamp: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter.date(from: stamp.replacingOccurrences(of: #"\.[0-9]+ "#, with: " ", options: .regularExpression))
    }

    /// A frame of the report as `MainThreadStack.symbols` names one: its image's name, then its symbol as an identifier
    /// with its offset, or the offset into the image.
    static func frame(_ frame: [String: Any], images: [String]) -> String {
        let image = (frame["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0] : nil } ?? "?"
        if let symbol = (frame["symbol"] as? String).flatMap(identifier) {
            return "\(image) \(symbol) + \(frame["symbolLocation"] as? Int ?? 0)"
        }
        return "\(image) + 0x\(String(frame["imageOffset"] as? Int ?? 0, radix: 16))"
    }

    /// The function a symbol as the report has it names: "closure #1 in KeyGuard.makeTap()" and "@objc
    /// Controller.handle(_:client:)" are KeyGuard.makeTap and Controller.handle, "-[NSApplication run]"
    /// NSApplication.run; nil for what isn't a name.
    static func identifier(_ symbol: String) -> String? {
        var name = Substring(symbol)
        if name.hasPrefix("-[") || name.hasPrefix("+["), name.hasSuffix("]") {
            name = name.dropFirst(2).dropLast()
            return name.split(separator: " ").joined(separator: ".")
        }
        let prefixes = ["@objc ", "@nonobjc ", "partial apply for ", "thunk for ", "specialized ", "merged ", "static ",
                        "implicit closure #", "closure #", "protocol witness for ", "reabstraction thunk helper for "]
        while let prefix = prefixes.first(where: name.hasPrefix) {
            name = name.dropFirst(prefix.count)
            // "closure #1 in …": the closure's number and "in".
            if prefix.hasSuffix("#"), let range = name.range(of: " in ") { name = name[range.upperBound...] }
        }
        let cut = name.prefix { $0 != "(" && $0 != "<" && $0 != " " }
        return cut.isEmpty ? nil : String(cut)
    }
}
