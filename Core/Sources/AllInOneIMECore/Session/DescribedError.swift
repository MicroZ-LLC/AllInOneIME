import Foundation

/// An error already said in the interface language (`UIText.describe`), passed on as its message.
public struct DescribedError: LocalizedError, Sendable {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}
