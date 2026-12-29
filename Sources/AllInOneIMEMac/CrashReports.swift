import Foundation

public struct CrashReport: Sendable, Equatable {
    public var time: Date
    public var name: String?
    public var stack: [String]
    public var build: UUID?

    public func stack(readBy build: UUID?) -> [String] {
        build != nil && self.build == build ? stack : stack.filter { !UnnamedFrame.isOne($0) }
    }
}

public enum CrashReports {
    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
    }

    public static func newest(in folder: URL = folder, process: String = "AllInOneIME",
                              skipIncomplete: Bool = true, modifiedSince: Date = .distantPast) -> CrashReport? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        else { return nil }
        let reports = files.filter { $0.pathExtension == "ips" && $0.lastPathComponent.hasPrefix(process + "-") }
            .map { file in (file, (try? file.resourceValues(forKeys: keys))?.contentModificationDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
        for (file, modified) in reports where modified >= modifiedSince {
            if let data = try? Data(contentsOf: file), let parts = split(data) {
                guard parts.header["bug_type"] as? String == "309" else { continue }
                if let report = parse(parts.header, body: parts.body) { return report }
            }
            if !skipIncomplete { return nil }
        }
        return nil
    }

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
        let used = body["usedImages"] as? [[String: Any]] ?? []
        let images = used.map { $0["name"] as? String ?? "?" }
        let own = images.firstIndex(of: UnnamedFrame.ownImage).flatMap { used[$0]["uuid"] as? String }
        let threads = body["threads"] as? [[String: Any]] ?? []
        let faulting = (body["faultingThread"] as? Int).flatMap { threads.indices.contains($0) ? threads[$0] : nil }
        let raised = body["lastExceptionBacktrace"] as? [[String: Any]]
        let frames = raised ?? faulting?["frames"] as? [[String: Any]] ?? []
        let stack = frames.enumerated().map { frame($1, images: images, isReturn: $0 > 0 || raised != nil) }
        return CrashReport(time: time, name: name, stack: stack, build: own.flatMap(UUID.init(uuidString:)))
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func date(_ stamp: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter.date(from: stamp.replacingOccurrences(of: #"\.[0-9]+ "#, with: " ", options: .regularExpression))
    }

    static func frame(_ frame: [String: Any], images: [String], isReturn: Bool = false) -> String {
        let image = (frame["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0] : nil } ?? "?"
        if let symbol = (frame["symbol"] as? String).flatMap(identifier) {
            return "\(image) \(symbol) + \(frame["symbolLocation"] as? Int ?? 0)"
        }
        let offset = max(frame["imageOffset"] as? Int ?? 0, 0)
        return UnnamedFrame.text(image: image, offset: isReturn ? max(offset, 1) - 1 : offset)
    }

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
            if prefix.hasSuffix("#"), let range = name.range(of: " in ") { name = name[range.upperBound...] }
        }
        let cut = name.prefix { $0 != "(" && $0 != "<" && $0 != " " }
        return cut.isEmpty ? nil : String(cut)
    }
}
