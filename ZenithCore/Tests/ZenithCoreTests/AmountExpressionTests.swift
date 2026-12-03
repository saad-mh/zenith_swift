import Testing
import ZenithCore

/// Port of the Android `AmountExpressionTest`.
struct AmountExpressionTests {
    private func typed(_ keys: String) -> String {
        keys.reduce("") { AmountExpression.typeKey($0, String($1)) }
    }

    @Test func addsAndSubtractsInPaise() {
        #expect(AmountExpression.evaluate("120+45.50-10") == 15_550)
        #expect(AmountExpression.evaluate("0.1+0.2") == 30)
        #expect(AmountExpression.evaluate("5+0") == 500)
    }

    @Test(arguments: ["", "5+", "5-5", "5-9", "999999999+999999999"])
    func refusesIncompleteOrUnusableSums(amount: String) {
        #expect(AmountExpression.evaluate(amount) == nil)
    }

    @Test func saysWhatIsWrong() {
        #expect(AmountExpression.problem("") == "Enter an amount")
        #expect(AmountExpression.problem("5+") == "Finish the sum")
        #expect(AmountExpression.problem("5-9") == "The total must be above zero")
        #expect(AmountExpression.problem("999999999+999999999") == "That total is too large")
        #expect(AmountExpression.problem("5+1") == nil)
    }

    @Test(arguments: [("12.345+5", "12.34+5"), ("5+-", "5-"), ("+-", ""), ("1.5+.2", "1.5+0.2"), ("7+08", "7+8")])
    func keypadKeepsEachFigureReadable(keys: String, amount: String) {
        #expect(typed(keys) == amount)
    }

    @Test func keypadLimitsDigitsAndTerms() {
        #expect(typed("1234567890") == "123456789")
        #expect(typed(String(repeating: "1+", count: 12)) == String(repeating: "1+", count: 9) + "111")
        #expect(AmountExpression.typeKey("12", AmountExpression.backspace) == "1")
    }

    @Test func showsGroupingAndTrueMinus() {
        #expect(AmountExpression.display("107070+5-1.50") == "1,07,070 + 5 − 1.50")
        #expect(AmountExpression.display("2450+") == "2,450 +")
        #expect(AmountExpression.display("12.") == "12.")
    }
}
