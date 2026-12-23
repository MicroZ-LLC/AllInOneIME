import SwiftUI

extension View {
    func addMenu(_ name: String, full reason: String? = nil, disabled: Bool? = nil) -> some View {
        fixedSize().disabled(disabled ?? (reason != nil)).help(reason ?? name).accessibilityLabel(name)
    }
}
