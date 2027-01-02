import AllInOneIMEMac
import Foundation
import InputMethodKit

extension VoiceModeController {
    @MainActor
    struct TextArrival {
        private static let looks: [Duration] = [.milliseconds(30), .milliseconds(70), .milliseconds(150), .milliseconds(300), .milliseconds(450)]
        private let client: IMKTextInput
        private let text: PlacedText
        private let caretBefore: Int

        init(_ text: String, in client: IMKTextInput) {
            (self.client, self.text, caretBefore) = (client, PlacedText(text), client.selectedRange().location)
        }

        func isSeen() async -> Bool {
            if let told = await pageHolds() { return told }
            for pause in Self.looks {
                try? await Task.sleep(for: pause)
                if isThere { return true }
            }
            return false
        }

        private func pageHolds() async -> Bool? {
            let (holds, text, app) = (AllInOneIMEInputController.focusedFieldReaders.pageHolds, text, client.bundleIdentifier())
            return await withCheckedContinuation { told in
                DispatchQueue.global(qos: .userInitiated).async { told.resume(returning: holds(text, app)) }
            }
        }

        private var isThere: Bool {
            let caret = client.selectedRange().location
            guard caret != NSNotFound, caret != caretBefore, caret > 0 else { return false }
            let length = min(caret, text.readLength)
            return client.attributedSubstring(from: NSRange(location: caret - length, length: length)).map { text.ends($0.string) } == true
        }
    }
}
