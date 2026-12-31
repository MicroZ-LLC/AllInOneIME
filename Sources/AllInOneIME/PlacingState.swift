import Foundation

struct PlacingState {
    struct Untold {
        var command = false
        var pending = false
        var markedAfter = false
    }

    typealias Step = @MainActor (AllInOneIMEInputController) -> Void

    var untold = Untold()
    var clipboardWasShown = false
    var pastedOver: (range: NSRange, text: String, fieldSession: Int)?
    var selectionMarked: (range: NSRange, text: String)?
    var replacing: Task<Void, Never>?
    var afterReplace: [Step]?

    mutating func takeSelectionMarked() -> (range: NSRange, text: String)? {
        defer { (untold, selectionMarked) = (Untold(), nil) }
        return selectionMarked
    }

    mutating func takePastedOver() -> (range: NSRange, text: String, fieldSession: Int)? {
        defer { pastedOver = nil }
        return pastedOver
    }

    mutating func endReplacing() -> [Step] {
        defer { (replacing, afterReplace) = (nil, nil) }
        return afterReplace ?? []
    }
}

extension AllInOneIMEInputController {
    @MainActor var pendingReplace: Task<Void, Never>? { placing.replacing }
}
