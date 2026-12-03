import Testing
import UIKit
@testable import Zenith

@MainActor
struct ComponentTests {
    // Expected values are Java's `String.hashCode` modulo 4, which is what Android uses.
    @Test func avatarTintMatchesAndroid() {
        #expect(Avatar.tintIndex("a") == 1)
        #expect(Avatar.tintIndex("ab") == 1)
        #expect(Avatar.tintIndex(" AB ") == 1)
        // A long name overflows Int32 to a negative hash.
        #expect(Avatar.tintIndex("polygenelubricants") == 0)
        #expect(Avatar.tintIndex("") == 0)
    }

    // Port of the Android `CategoryIconsTest`.
    @Test func everySeededValueHasAnIcon() {
        for key in ["TAG", "DINE", "COMMUTE", "BILL", "MORE", "💰", "🎁"] {
            #expect(CategoryIconOption.named(key) != nil, "\(key)")
        }
    }

    @Test func keysAreUniqueAndSymbolsExist() {
        #expect(Set(CategoryIconOption.all.map(\.key)).count == CategoryIconOption.all.count)
        for option in CategoryIconOption.all {
            #expect(UIImage(systemName: option.symbol) != nil, "\(option.symbol)")
        }
    }

    @Test(arguments: [(1.15, "115%"), (0.996, "99%"), (0, "0%"), (-0.2, "0%")])
    func percentIsRoundedDownAndNotCapped(ratio: Double, text: String) {
        #expect(ProgressTrack.percent(ratio) == text)
    }

    @Test func unknownAndMissingKeysFallBack() {
        #expect(CategoryIconOption.named("FROM_THE_FUTURE") == nil)
        for key in ["FROM_THE_FUTURE", "", " \n", nil] {
            #expect(CategoryIconOption.fallbackGlyph(key: key, name: "coffee") == "C")
        }
        #expect(CategoryIconOption.fallbackGlyph(key: "🏷️", name: "coffee") == "🏷️")
        #expect(CategoryIconOption.fallbackGlyph(key: nil, name: " ") == "?")
    }
}
