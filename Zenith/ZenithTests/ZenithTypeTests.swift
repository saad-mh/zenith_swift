import Testing
import UIKit
@testable import Zenith

@MainActor
struct ZenithTypeTests {
    // A wrong name or a missing UIAppFonts entry falls back to the system font without any error.
    @Test(arguments: ZenithTextStyle.allCases)
    func fontIsBundled(style: ZenithTextStyle) {
        let font = UIFont(name: style.fontName, size: style.size)
        #expect(font?.familyName == "Work Sans")
        // The weight is the named instance, so the resolved face must be the one asked for.
        #expect(font?.fontName == style.fontName)
    }

    @Test(arguments: [
        (ZenithTextStyle.display, "WorkSansRoman-Medium"), (.heading, "WorkSansRoman-SemiBold"),
        (.subheading, "WorkSansRoman-SemiBold"), (.body, "WorkSans-Regular"), (.bodyStrong, "WorkSansRoman-SemiBold"),
        (.numeric, "WorkSansRoman-SemiBold"), (.caption, "WorkSansRoman-Medium"),
    ])
    func weights(style: ZenithTextStyle, face: String) {
        #expect(style.fontName == face)
    }

    @Test func licenceIsBundled() {
        #expect(Bundle.main.url(forResource: "OFL-WorkSans", withExtension: "txt") != nil)
    }
}
