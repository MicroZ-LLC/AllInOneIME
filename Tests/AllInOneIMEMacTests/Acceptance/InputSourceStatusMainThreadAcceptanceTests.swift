import AllInOneIMEMac
import Foundation
import Testing

struct InputSourceStatusMainThreadAcceptanceTests {
    private let missingID = "com.example.allinoneime.never"

    @Test @MainActor func measureCurrentRegistrationWait() {
        let check = InputSourceCheck(id: missingID, state: { InputSourceState() }, register: {
            // swiftlint:disable:next blocking_call
            Thread.sleep(forTimeInterval: 2)
        })
        let started = Date()
        let enabled = check.isEnabled()
        let elapsed = Date().timeIntervalSince(started)
        print(String(format: "INPUT SOURCE MAIN THREAD MEASURE %.3f s", elapsed))
        #expect(!enabled)
    }

    @Test @MainActor func unregisteredSourceReturnsFromMainThreadBeforeRegistrationFinishes() async throws {
        let check = InputSourceCheck(id: missingID, state: { InputSourceState() }, register: {
            // swiftlint:disable:next blocking_call
            Thread.sleep(forTimeInterval: 2)
        })
        var answer: Bool?
        let started = Date()
        check.isEnabled(completion: { enabled in answer = enabled })
        let callElapsed = Date().timeIntervalSince(started)
        #expect(callElapsed < 0.1, "The main thread waited \(callElapsed) s for input source registration")

        let deadline = started.addingTimeInterval(60)
        while answer == nil, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(answer == false, "The missing input source did not report disabled within 60 s")
    }
}
