import Foundation

public final class ExternalDisks: @unchecked Sendable {
    public static let shared = ExternalDisks()

    private let lock = NSLock()
    private var searched = false

    public init() {}

    public var areSearched: Bool { lock.withLock { searched } }

    public func search() { lock.withLock { searched = true } }
}
