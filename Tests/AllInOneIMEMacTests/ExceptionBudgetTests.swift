import AllInOneIMEMac
import Testing

/// Which exceptions `ExceptionLog` logs in a run (`ExceptionBudget`): 5 of a kind (its name and its reason's start), at
/// most 200 kinds and then only those raised off the main thread, and the one looked for (raised off the main thread,
/// about the main thread) past those limits.
struct ExceptionBudgetTests {
    static let geometry = "NSWindow geometry should only be modified on the main thread!"

    /// How many of `count` raised alike are allowed.
    static func allowed(_ budget: inout ExceptionBudget, _ count: Int, name: String, reason: String, onMain: Bool) -> Int {
        (0..<count).filter { _ in budget.allows(name: name, reason: reason, onMain: onMain) }.count
    }

    @Test func fiveOfAKindAndAKindIsItsNameAndItsReasonsStart() {
        var budget = ExceptionBudget()
        let repeated = Self.allowed(&budget, 6, name: "Repeated", reason: "raised again", onMain: true)
        let otherReason = Self.allowed(&budget, 6, name: "Repeated", reason: "another reason", onMain: true)
        let otherName = Self.allowed(&budget, 1, name: "Other", reason: "raised again", onMain: true)
        let start = String(repeating: "x", count: 80)
        let first = Self.allowed(&budget, 3, name: "Long", reason: start + "a", onMain: true)
        let alike = Self.allowed(&budget, 3, name: "Long", reason: start + "b", onMain: true)
        #expect(repeated == 5)
        #expect(otherReason == 5, "another reason under the same name is another kind")
        #expect(otherName == 1)
        #expect(first == 3 && alike == 2, "reasons alike in their first 80 characters are one kind")
    }

    @Test func pastTwoHundredKindsOnlyThoseOffTheMainThreadFiftyMore() {
        var budget = ExceptionBudget()
        let kinds = (0..<200).filter { budget.allows(name: "Kind", reason: "\($0)", onMain: true) }.count
        let newOnMain = budget.allows(name: "Kind", reason: "new on main", onMain: true)
        let offMain = Self.allowed(&budget, 60, name: "Kind", reason: "new off main", onMain: false)
        let pastThose = budget.allows(name: "Kind", reason: "newer off main", onMain: false)
        let known = Self.allowed(&budget, 6, name: "Kind", reason: "7", onMain: true)
        #expect(kinds == 200)
        #expect(!newOnMain)
        #expect(offMain == 50)
        #expect(!pastThose, "50 more in all")
        #expect(known == 4, "a kind already there keeps its 5")
    }

    /// The exception looked for (0.7.8's hang) is logged though one of its name is raised over and over, and though
    /// 200 kinds were logged.
    @Test func oneRaisedOffTheMainThreadAboutTheMainThreadIsLoggedPastTheLimits() {
        var budget = ExceptionBudget()
        let name = "NSInternalInconsistencyException"
        let onMain = Self.allowed(&budget, 100, name: name, reason: Self.geometry, onMain: true)
        for kind in 0..<300 { _ = budget.allows(name: name, reason: "kind \(kind)", onMain: kind < 250) }
        let offMain = Self.allowed(&budget, 60, name: name, reason: Self.geometry, onMain: false)
        let pastThose = budget.allows(name: name, reason: "Must only be used from the MAIN THREAD", onMain: false)
        var fresh = ExceptionBudget()
        let first = Self.allowed(&fresh, 60, name: name, reason: Self.geometry, onMain: false)
        #expect(onMain == 5, "raised on the main thread, it's any other kind")
        #expect(offMain == 50)
        #expect(!pastThose, "50 past the limits a run")
        #expect(first == 55, "5 of its kind, then 50 past the limits")
    }
}
