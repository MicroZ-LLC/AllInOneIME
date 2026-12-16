import Foundation
import Testing

/// A successful page goes straight to the caller, without the window fallback's focus check.
/// The AX reader lives in the executable, so check the order of its calls in the source.
struct PageSnapshotPrivacyTests {
    @Test func aSuccessfulSnapshotRechecksFocusBeforeSelectionAndBeforeReturning() throws {
        let source = try AuditCSource.code("Sources/AllInOneIME/PageContextReader.swift")
        let read = try AuditCSource.block(source, "func readPage(")
        let snapshot = try #require(read.range(of: "snapshot.node("))
        let selection = try #require(read.range(of: "kAXSelectedTextAttribute"))
        let result = try #require(read.range(of: "return context"))
        let check = #"try\s+checkedFocus\(\s*app,\s*expected:\s*(windowFocus|focused)\b"#
        let beforeSelection = read[snapshot.upperBound..<selection.lowerBound]
        let beforeReturn = read[selection.upperBound..<result.lowerBound]
        #expect(beforeSelection.range(of: check, options: .regularExpression) != nil,
                "Focus can move to a password field or secure input can start during the snapshot")
        #expect(beforeReturn.range(of: check, options: .regularExpression) != nil,
                "Focus can change again while reading the selection and the page attributes")
        let gate = try AuditCSource.block(source, "func checkedFocus(")
        #expect(gate.contains("SecureInput.isOn"))
        #expect(gate.contains("CFEqual("))
    }
}
