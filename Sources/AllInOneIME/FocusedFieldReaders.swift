import AllInOneIMEMac
import Foundation

struct FocusedFieldReaders {
    var isSecure: @Sendable (String?) -> Bool? = { FocusedField.isSecure(in: $0) }
    var isSecureInPage: @Sendable (String?) -> Bool? = { FrontContextReader.isPasswordInPage(of: $0) }
    var pageField: @Sendable (_ app: String?) -> PageField? = { SelectedText.pageField(in: $0) }
    var pageHolds: @Sendable (_ text: PlacedText, _ app: String?) -> Bool? = { SelectedText.pageHolds($0, in: $1) }
    var keepPageAwake: @Sendable (_ app: String?, _ busy: @MainActor () -> Bool) async -> Void = { await SelectedText.keepPageAwake($0, while: $1) }
    var frame: @Sendable (CGFloat) -> NSRect? = { FocusedField.frame(top: $0) }
}
