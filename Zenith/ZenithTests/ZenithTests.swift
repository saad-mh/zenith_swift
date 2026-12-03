import Testing
import ZenithCore
@testable import Zenith

struct ZenithTests {
    @Test func appLinksCore() {
        #expect(ZenithCore.exportFormat == "zenith")
    }
}
