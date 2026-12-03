import Testing
import ZenithCore

/// Port of the Android `MoneyFormatterTest` (`compact` follows with #7).
struct MoneyFormatterTests {
    @Test(arguments: [
        (0, "₹0"), (1, "₹0.01"), (5, "₹0.05"), (100, "₹1"), (42_000, "₹420"), (42_050, "₹420.50"),
        (1_200_000, "₹12,000"), (10_707_000, "₹1,07,070"), (1_000_000_000, "₹1,00,00,000"),
        (10_000_000_000, "₹10,00,00,000"), (Int64.max, "₹92,23,37,20,36,85,47,758.07"),
        (Int64.min, "−₹92,23,37,20,36,85,47,758.08"), (-42_000, "−₹420"), (-1, "−₹0.01"),
    ] as [(Int64, String)])
    func formats(paise: Int64, text: String) {
        #expect(MoneyFormatter.format(paise).text == text)
    }

    @Test func signedShowsPlusOnGainsOnly() {
        #expect(MoneyFormatter.format(1_200_000, signed: true).text == "+₹12,000")
        #expect(MoneyFormatter.format(0, signed: true).text == "₹0")
        #expect(MoneyFormatter.format(-42_000, signed: true).text == "−₹420")
    }

    @Test func centsAreSplitOutForMuting() {
        #expect(MoneyFormatter.format(107_050).whole == "1,070")
        #expect(MoneyFormatter.format(107_050).cents == "50")
        #expect(MoneyFormatter.format(42_000).cents == nil)
    }

    @Test func spokenFormReadsSignsAsWords() {
        #expect(MoneyFormatter.format(-42_000).spoken == "minus rupees 420")
        #expect(MoneyFormatter.format(1_200_000, signed: true).spoken == "plus rupees 12,000")
        #expect(MoneyFormatter.format(107_050).spoken == "rupees 1,070 and 50 paise")
        #expect(MoneyFormatter.format(0).spoken == "rupees 0")
    }
}
