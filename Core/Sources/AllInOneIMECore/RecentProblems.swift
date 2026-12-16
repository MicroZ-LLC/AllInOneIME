import Foundation

/// The problems the input method logged lately, for `@reportissue` (0.7.8): its main thread's stalls (the Mac's
/// `MainThreadWatchdog`, "hang"), the Objective-C exceptions raised in its process (`ExceptionLog`, "exception") and the
/// last crash, read at launch from the report macOS wrote for it (the Mac's `CrashReports`, "crash"), each its kind,
/// when, and the top frames of its stack that are the input method's own, by their symbol names: never a path, an
/// address, an exception's reason, or anything typed. Kept in memory only (`shared`); a report lists those of the last
/// `window`.
public struct RecentProblems: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case hang, exception, crash
    }

    public struct Problem: Equatable, Sendable {
        public var kind: Kind
        /// An exception's name ("NSInvalidArgumentException") or a crash's ("EXC_CRASH:SIGABRT"), only when it is an
        /// identifier; nil for a hang.
        public var name: String?
        public var time: Date
        /// The symbols of the top frames that are the input method's own (`ownFrames`), the top first.
        public var frames: [String]

        public init(kind: Kind, name: String? = nil, time: Date, frames: [String]) {
            self.kind = kind
            self.name = name
            self.time = time
            self.frames = frames
        }
    }

    /// How far back a report looks.
    public static let window: TimeInterval = 24 * 60 * 60
    /// The most kept (the oldest go first), the most a report lists one by one, and the frames kept of each.
    public static let limit = 50, listed = 5, framesKept = 3
    /// The images whose frames are the input method's own: its executable (its Swift modules are linked into it), and its
    /// modules by name where they are images of their own.
    public static let ownImages: Set<String> = ["AllInOneIME", "AllInOneIMECore", "AllInOneIMEMac", "AllInOneIMEText",
                                                "AllInOneIMEWire", "AllInOneIMERime"]

    /// Every field's: the process's (the Mac's hang log feeds it).
    public static let shared = Locked(initialState: RecentProblems())

    public private(set) var problems: [Problem] = []

    public init() {}

    /// Keeps a problem of `kind` at `time` with the stack it was logged with (`Thread.callStackSymbols`' lines, or
    /// `MainThreadStack.symbols`'), of which only the own frames' symbols are kept; an exception's `name` only as an
    /// identifier.
    public mutating func record(_ kind: Kind, name: String? = nil, stack: [String], at time: Date) {
        let name = name.flatMap { Self.isIdentifier($0, limit: 80) ? $0 : nil }
        problems.append(Problem(kind: kind, name: name, time: time, frames: Self.ownFrames(stack)))
        if problems.count > Self.limit { problems.removeFirst(problems.count - Self.limit) }
    }

    /// What a report says of those of the last `window` before `now`: nothing when there are none; else how many of each
    /// kind, then the latest `listed`, the latest first: the kind, how long ago, the own frames ("hang 2.5 h ago:
    /// InputSession.handle ← …").
    public func lines(now: Date) -> [String] {
        let recent = problems.filter { now.timeIntervalSince($0.time) <= Self.window && $0.time <= now.addingTimeInterval(60) }
        guard !recent.isEmpty else { return [] }
        let counts = [Kind.hang, .exception, .crash].compactMap { kind -> String? in
            let count = recent.filter { $0.kind == kind }.count
            return count == 0 ? nil : "\(count) \(kind.rawValue)\(count == 1 ? "" : kind == .crash ? "es" : "s")"
        }
        var lines = ["Recent problems (24 h): " + counts.joined(separator: ", ")]
        for problem in recent.suffix(Self.listed).reversed() {
            let kind = problem.kind.rawValue + (problem.name.map { " " + $0 } ?? "")
            let frames = problem.frames.isEmpty ? "" : ": " + problem.frames.joined(separator: " ← ")
            lines.append("\(kind) \(Self.ago(now.timeIntervalSince(problem.time)))\(frames)")
        }
        return lines
    }

    /// "5 min ago", "2.5 h ago".
    static func ago(_ seconds: TimeInterval) -> String {
        let seconds = max(0, seconds)
        if seconds < 3600 { return "\(Int(seconds / 60)) min ago" }
        return String(format: "%.1f h ago", seconds / 3600)
    }

    /// The symbols of the top `framesKept` frames of `stack` that are one of `ownImages`, the top first. A frame is
    /// `Thread.callStackSymbols`' ("3   AllInOneIME   0x0000000104f0b2c8 $s11AllInOneIME…F + 100") or
    /// `MainThreadStack.symbols`' ("AllInOneIME $s11AllInOneIME…F + 100"); its image is its file's name, never its path.
    /// A symbol is kept only as an identifier (a mangled Swift name, an Objective-C selector's characters): anything else,
    /// an address or a frame without a symbol, isn't.
    public static func ownFrames(_ stack: [String], images: Set<String> = ownImages, limit: Int = framesKept) -> [String] {
        var kept: [String] = []
        for frame in stack where kept.count < limit {
            guard let symbol = ownSymbol(frame, images: images), kept.last != symbol else { continue }
            kept.append(symbol)
        }
        return kept
    }

    /// `frame`'s symbol when its image is one of `images` and the symbol an identifier.
    static func ownSymbol(_ frame: String, images: Set<String>) -> String? {
        var parts = frame.split(whereSeparator: \.isWhitespace).map(String.init)
        if let first = parts.first, first.allSatisfy(\.isNumber) { parts.removeFirst() }  // the frame's number
        guard parts.count >= 2, images.contains(parts[0]) else { return nil }
        parts.removeFirst()
        if parts.first?.hasPrefix("0x") == true { parts.removeFirst() }  // the address
        guard let symbol = parts.first, !symbol.hasPrefix("0x"), isIdentifier(symbol, limit: 300) else { return nil }
        return symbol
    }

    /// Letters, digits, "_", "$", "." and ":" only (a Swift mangled name, a selector), at most `limit` of them.
    static func isIdentifier(_ text: String, limit: Int) -> Bool {
        !text.isEmpty && text.count <= limit && text.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "_$.:".unicodeScalars.contains($0))
        }
    }
}
