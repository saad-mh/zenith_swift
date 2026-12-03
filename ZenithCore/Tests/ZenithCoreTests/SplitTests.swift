import Foundation
import Testing
import ZenithCore

/// Port of the Android `SplitTest`.
struct SplitTests {
    private let dev = UUID()
    private let kabir = UUID()

    @Test func equalSplitLeavesOddPaiseWithYou() {
        let owed = Split.equal(1000, others: [dev, kabir])
        #expect(owed == [dev: 333, kabir: 333])
    }

    @Test func aPersonListedTwiceCountsOnce() {
        #expect(Split.equal(900, others: [dev, dev]) == [dev: 450])
    }

    @Test func requestFollowsTheGroupingAndTrimsTheIdUsedAsName() {
        let message = paymentRequest(
            [Owed(name: "Dev", amount: 10_707_000)], about: "Rent", upiId: " a@upi\n", payeeName: "",
            grouping: .international
        )
        #expect(message.contains("Dev: ₹107,070\n"))
        #expect(message.contains("pa=a%40upi&pn=a%40upi&"))
    }

    @Test func customCannotExceedTheTotal() {
        #expect(Split.custom(1000, amounts: [dev: 700]) == [dev: 700])
        #expect(Split.custom(1000, amounts: [dev: 700, kabir: 301]) == nil)
        #expect(Split.custom(1000, amounts: [dev: -1]) == nil)
        #expect(Split.custom(1000, amounts: [dev: .max, kabir: .max]) == nil)
    }

    @Test func itemsSplitByWhoHadThemAndTheRestEqually() throws {
        let items = [
            SplitItem(amount: 600, participants: [.you, .payee(dev)]),
            SplitItem(amount: 101, participants: [.payee(dev), .payee(kabir)]),
        ]
        // 299 left over, shared three ways: 99 each to the others.
        let owed = try #require(Split.byItems(1000, others: [dev, kabir], items: items))
        #expect(owed == [dev: 300 + 99 + 51, kabir: 99 + 50])
    }

    @Test func itemsMustFitAndHaveSomeone() {
        #expect(Split.byItems(100, others: [dev], items: [SplitItem(amount: 101, participants: [.payee(dev)])]) == nil)
        #expect(Split.byItems(100, others: [dev], items: [SplitItem(amount: 10, participants: [])]) == nil)
    }

    @Test func requestCarriesAUpiLinkOnlyWithAnId() {
        let owed = [Owed(name: "Dev", amount: 78_000), Owed(name: "Kabir", amount: 78_000)]
        #expect(paymentRequest(owed, about: "Biryani", upiId: "", payeeName: "Aarav")
            == "Your share of Biryani:\nDev: ₹780\nKabir: ₹780")
        #expect(paymentRequest(owed, about: "Biryani", upiId: "a@upi", payeeName: "Aarav M")
            .hasSuffix("Pay: upi://pay?pa=a%40upi&pn=Aarav%20M&am=780&cu=INR&tn=Biryani"))
    }

    @Test func requestLeavesOutTheAmountWhenSharesDifferAndEncodesSeparators() {
        let owed = [Owed(name: "Dev", amount: 1), Owed(name: "Kabir", amount: 2)]
        #expect(paymentRequest(owed, about: "A&B=ü", upiId: "a@upi", payeeName: " ")
            .hasSuffix("pa=a%40upi&pn=a%40upi&cu=INR&tn=A%26B%3D%C3%BC"))
    }
}
