enum LarkSuggestionQuestions {
    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import InputMethodKit
    import ObjectiveC

    enum Questions {
        nonisolated(unsafe) static var counts = false
        nonisolated(unsafe) static var keysCame = 0
        nonisolated(unsafe) static var placeIsTold = true
        nonisolated(unsafe) private static var number = 0
        nonisolated(unsafe) private static var first = 0
        nonisolated(unsafe) private static var keys: [LarkSuggestion.Press] = []
        nonisolated(unsafe) private static var begun: () -> Bool = { false }
        nonisolated(unsafe) private static var keyComes: (LarkSuggestion.Press) -> Void = { _ in }

        static func count(once begun: @escaping () -> Bool, _ keys: [LarkSuggestion.Press], from question: Int,
                          comes: @escaping (LarkSuggestion.Press) -> Void) {
            (self.begun, self.keys, keyComes) = (begun, keys, comes)
            (number, first, counts) = (0, question, true)
        }

        static func quietly<Value>(_ body: () -> Value) -> Value {
            let counted = counts
            counts = false
            defer { counts = counted }
            return body()
        }

        private static func asked() {
            guard counts, Thread.isMainThread, begun() else { return }
            number += 1
            guard number >= first, !keys.isEmpty else { return }
            let key = keys.removeFirst()
            keysCame += 1
            quietly { keyComes(key) }
        }

        private static func method(_ question: Selector) -> Method {
            guard let method = class_getInstanceMethod(HarnessTextClient.self, question) else { fail("nobody can ask the field for \(question)") }
            return method
        }

        static func standIn() {
            typealias Range = @convention(c) (AnyObject, Selector) -> NSRange
            typealias Length = @convention(c) (AnyObject, Selector) -> Int
            for question in [#selector(HarnessTextClient.selectedRange), #selector(HarnessTextClient.markedRange)] {
                let real = unsafeBitCast(method_getImplementation(method(question)), to: Range.self)
                let told: @convention(block) (AnyObject) -> NSRange = { field in
                    asked()
                    return real(field, question)
                }
                replace(method(question), "\(question)", with: told)
            }
            let length = #selector(HarnessTextClient.length)
            let real = unsafeBitCast(method_getImplementation(method(length)), to: Length.self)
            let told: @convention(block) (AnyObject) -> Int = { field in
                asked()
                return real(field, length)
            }
            replace(method(length), "\(length)", with: told)
            placesStandIn()
            textsStandIn()
        }

        private static func placesStandIn() {
            typealias Rectangle = @convention(c) (AnyObject, Selector, NSRange, NSRangePointer?) -> NSRect
            typealias Attributes = @convention(c) (AnyObject, Selector, Int, UnsafeMutablePointer<NSRect>?) -> NSDictionary?
            let place = #selector(HarnessTextClient.firstRect(forCharacterRange:actualRange:))
            let line = #selector(HarnessTextClient.attributes(forCharacterIndex:lineHeightRectangle:))
            let realPlace = unsafeBitCast(method_getImplementation(method(place)), to: Rectangle.self)
            let realLine = unsafeBitCast(method_getImplementation(method(line)), to: Attributes.self)
            let toldPlace: @convention(block) (AnyObject, NSRange, NSRangePointer?) -> NSRect = { field, range, actual in
                asked()
                let typed = (field as? HarnessTextClient)?.textView.string.utf16.count ?? 0
                return placeIsTold && NSMaxRange(range) <= typed ? realPlace(field, place, range, actual) : .zero
            }
            let toldLine: @convention(block) (AnyObject, Int, UnsafeMutablePointer<NSRect>?) -> NSDictionary? = { field, index, rectangle in
                asked()
                let attributes = realLine(field, line, index, rectangle)
                if !placeIsTold { rectangle?.pointee = .zero }
                return attributes
            }
            replace(method(place), "\(place)", with: toldPlace)
            replace(method(line), "\(line)", with: toldLine)
        }

        private static func textsStandIn() {
            typealias Attributed = @convention(c) (AnyObject, Selector, NSRange) -> NSAttributedString?
            typealias Plain = @convention(c) (AnyObject, Selector, NSRange, NSRangePointer?) -> NSString?
            let attributed = #selector(HarnessTextClient.attributedSubstring(from:)), plain = #selector(HarnessTextClient.string(from:actualRange:))
            let realAttributed = unsafeBitCast(method_getImplementation(method(attributed)), to: Attributed.self)
            let realPlain = unsafeBitCast(method_getImplementation(method(plain)), to: Plain.self)
            let toldAttributed: @convention(block) (AnyObject, NSRange) -> NSAttributedString? = { field, range in
                asked()
                return realAttributed(field, attributed, range)
            }
            let toldPlain: @convention(block) (AnyObject, NSRange, NSRangePointer?) -> NSString? = { field, range, actual in
                asked()
                return realPlain(field, plain, range, actual)
            }
            replace(method(attributed), "\(attributed)", with: toldAttributed)
            replace(method(plain), "\(plain)", with: toldPlain)
        }
    }

    enum VoiceOver {
        nonisolated(unsafe) static var announced = 0

        @MainActor
        static func standIn() {
            let isOn: @convention(block) (AnyObject) -> Bool = { _ in
                announced += 1
                return false
            }
            let asked = #selector(getter: NSWorkspace.isVoiceOverEnabled)
            replace(class_getInstanceMethod(object_getClass(NSWorkspace.shared), asked), "whether VoiceOver is on", with: isOn)
            CandidatePanel.shared.view.announceAccessibility = { _ in }
        }
    }
    """#
}
