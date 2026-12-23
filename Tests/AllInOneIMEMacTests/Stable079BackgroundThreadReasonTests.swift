import AllInOneIMEMac
import Testing

struct Stable079BackgroundThreadReasonTests {
    @Test func appKitsLayoutEngineReasonIsAboutTheMainThreadOnly() {
        let reason = "Modifications to the layout engine must not be performed from a background thread after it has been accessed from the main thread."
        #expect(ExceptionBudget.isMainThreadOnly(reason: reason))
    }

    @Test(arguments: [
        "The background thread ended before its work was done",
        "A background thread and the main thread changed the array at the same time",
        "The main thread did not answer in time",
        "Object 0x600000c0 was released on a background thread",
        "The index must not be negative",
    ])
    func anOrdinaryReasonIsNot(_ reason: String) {
        #expect(!ExceptionBudget.isMainThreadOnly(reason: reason))
    }
}
