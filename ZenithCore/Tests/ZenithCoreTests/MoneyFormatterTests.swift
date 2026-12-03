import Testing
import ZenithCore

/// Port of the Android `MoneyFormatterTest` and `MoneyParseTest`.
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

    @Test(arguments: [
        (0, "0"), (9_999, "100"), (100_000, "1k"), (99_950, "1k"), (2_430_000, "24.3k"), (2_434_000, "24.3k"),
        (2_435_000, "24.4k"), (42_000_000, "420k"), (99_999_500, "1M"), (150_000_000, "1.5M"),
        (1_000_000_000_000, "10B"), (-2_430_000, "−24.3k"), (-49, "0"), (-50, "−1"), (Int64.min, "−92233720.4B"),
    ] as [(Int64, String)])
    func compactUsesShortSuffixesAndRoundsHalfUp(paise: Int64, text: String) {
        #expect(MoneyFormatter.compact(paise) == text)
    }

    @Test func internationalGroupingUsesThrees() {
        #expect(MoneyFormatter.format(10_707_000, grouping: .international).text == "₹107,070")
        #expect(MoneyFormatter.format(10_000_000_000, grouping: .international).text == "₹100,000,000")
    }

    @Test(arguments: [("650", 65_000), ("650.5", 65_050), (" 1,07,070 ", 10_707_000), (".05", 5), ("5.", 500)] as [(String, Int64)])
    func parseReadsRupeesIntoPaise(input: String, paise: Int64) {
        #expect(MoneyFormatter.parse(input) == paise)
    }

    @Test(arguments: ["", "0", "-5", "+5", "1.234", "abc", "1e3", "1.2.3", ".", "999999999999999999", "٥"])
    func parseRefusesAnythingElse(input: String) {
        #expect(MoneyFormatter.parse(input) == nil)
    }

    @Test func plainRoundTrips() {
        #expect(MoneyFormatter.plain(65_000) == "650")
        #expect(MoneyFormatter.plain(65_005) == "650.05")
        #expect(MoneyFormatter.plain(-5) == "-0.05")
    }
}

struct DecimalCommaTests {
    @Test func aCommaFromTheDecimalKeyIsNotGrouping() {
        #expect(MoneyFormatter.parse("12,50", decimalSeparator: ",") == 1_250)
        #expect(MoneyFormatter.parse("12.50", decimalSeparator: ",") == 1_250)
        #expect(MoneyFormatter.parse("1.250,50", decimalSeparator: ",") == nil)
        #expect(MoneyFormatter.parse("1,250", decimalSeparator: ".") == 125_000)
    }
}
