import Testing
import UIKit
@testable import Zenith

@MainActor
struct ZenithTypeTests {
    // A wrong name or a missing UIAppFonts entry falls back to the system font without any error.
    @Test(arguments: ZenithTextStyle.allCases)
    func fontIsBundled(style: ZenithTextStyle) {
        #expect(UIFont(name: style.fontName, size: style.size)?.familyName == "Work Sans")
    }

    @Test func licenceIsBundled() {
        #expect(Bundle.main.url(forResource: "OFL-WorkSans", withExtension: "txt") != nil)
    }
}
