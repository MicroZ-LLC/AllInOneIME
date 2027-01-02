import AllInOneIMEMac
import Foundation

struct PageReaders {
    @MainActor static var shared = PageReaders()

    var field: @Sendable (_ app: String?, _ patience: TimeInterval) -> PageField? = { SelectedText.pageField(in: $0, patience: $1) }
    var tellsNoField: @Sendable (_ app: String?) -> Bool = { FocusedField.tellsNoTextField(in: $0) }
    var holds: @Sendable (_ text: PlacedText, _ app: String?) -> Bool? = { SelectedText.pageHolds($0, in: $1) }
    var keepAwake: @Sendable (_ app: String?, _ busy: @MainActor () -> Bool) async -> Void = { await SelectedText.keepPageAwake($0, while: $1) }
}
