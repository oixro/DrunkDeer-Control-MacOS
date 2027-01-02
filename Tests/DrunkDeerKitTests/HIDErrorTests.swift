import IOKit
import Testing
@testable import DrunkDeerKit

@Suite struct HIDErrorTests {
    @Test func setReportFailureMapsNotPermitted() {
        #expect(HIDError.setReportFailure(kIOReturnNotPermitted) == .notPermitted)
    }

    @Test func setReportFailureMapsOtherErrorsToTransport() {
        #expect(HIDError.setReportFailure(kIOReturnNotOpen) == .transport("SetReport \(kIOReturnNotOpen)"))
    }

    @Test func notPermittedHasLocalizedDescription() {
        #expect(!(HIDError.notPermitted.errorDescription ?? "").isEmpty)
    }
}
