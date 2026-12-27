import AllInOneIMECore
import Foundation

public enum Osascript {
    public static let executable = URL(fileURLWithPath: "/usr/bin/osascript")

    public static let timeout: TimeInterval =
        ProcessInfo.processInfo.environment["ALLINONEIME_OSASCRIPT_TIMEOUT"]
        .flatMap(TimeInterval.init).flatMap { $0 > 0 ? $0 : nil } ?? 30

    public static func run(_ arguments: [String], input: Data? = nil) throws -> ProcessOutput.Result {
        try ProcessOutput.run(executable, arguments, input: input, timeout: timeout)
    }
}
