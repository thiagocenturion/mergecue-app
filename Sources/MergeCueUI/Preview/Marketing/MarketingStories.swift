import Foundation
import MergeCueCore

/// The agent work of each marketing story: what the agent changed, ran and proposes to say.
nonisolated extension PreviewWorld {
    // MARK: Use case 1: review comment, fixed by Claude Code

    func marketingPromoTask(_ catalog: MarketingCatalog, _ ids: MarketingAttentionIDs, stage: MarketingStage) -> TaskRecord {
        let thread = catalog.promo.threads[0]
        return marketingTask(MarketingTaskSpec(
            id: MarketingTaskIDs.promo, type: .fixReview, snapshot: catalog.promo, attentionID: ids.promo, thread: thread,
            createdFrom: "Created from @tomasherrera's requested change (Fix now)", mapped: "~/Code/checkout-api",
            agent: "Claude Code", runID: "run_8d41c2",
            investigating: "how Quote applies promos and tax per shipment",
            editing: "discount each line before tax.Compute",
            changedPaths: "internal/pricing/discount.go, internal/pricing/discount_test.go",
            testCommand: "go test ./internal/pricing/...", testsPassed: 63, testOutput: Self.promoTests,
            diff: Self.promoDiff, additions: 24, deletions: 6, files: 2,
            summary: "Moved the promo ahead of tax.Compute and round each line half-even, so VAT is charged on the discounted "
                + "subtotal and split shipments match the invoice to the cent.",
            reply: "Good catch. The promo now applies per line before `tax.Compute`, rounded half-even, so VAT is charged on the "
                + "discounted subtotal. Added a split-shipment test (3 lines, 2 shipments) and a per-line rounding test.",
            risks: ["Quotes cached before the deploy keep their old totals until they expire (15 min)."],
            workingFor: 2, readyAfter: 2.5, readyAgo: 0.4
        ), stage: stage)
    }

    static let promoDiff = """
    diff --git a/internal/pricing/discount.go b/internal/pricing/discount.go
    index 4c1e9a2..b7d03f5 100644
    --- a/internal/pricing/discount.go
    +++ b/internal/pricing/discount.go
    @@ -134,9 +134,9 @@ func (p *Pricer) Quote(ctx context.Context, cart Cart) (Quote, error) {
     \tfor _, shipment := range cart.Shipments {
    -\t\tsubtotal := shipment.Subtotal()
    -\t\ttaxed := tax.Compute(subtotal, shipment.Region)
    -\t\ttotal := taxed
    -\t\tif cart.Promo != nil {
    -\t\t\ttotal = cart.Promo.Apply(taxed)
    -\t\t}
    +\t\t// Discount each line before tax; round per line.
    +\t\tvar subtotal money.Amount
    +\t\tfor _, line := range shipment.Lines {
    +\t\t\tsubtotal = subtotal.Add(cart.Promo.ApplyLine(line).RoundHalfEven())
    +\t\t}
    +\t\ttotal := tax.Compute(subtotal, shipment.Region)
     \t\tq.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID, Total: total})
     \t}
    diff --git a/internal/pricing/discount_test.go b/internal/pricing/discount_test.go
    index 9a7f310..e21c4d8 100644
    --- a/internal/pricing/discount_test.go
    +++ b/internal/pricing/discount_test.go
    @@ -88,1 +88,19 @@ func TestQuoteSingleShipment(t *testing.T) {
     }
    +
    +func TestPromoAppliesBeforeTaxOnSplitShipment(t *testing.T) {
    +\tcart := fixtures.SplitCart(t, "DE", 24.99, 24.99, 24.99) // 3 lines, 2 shipments
    +\tcart.Promo = promo.Percent(20)
    +
    +\tq, err := pricing.New().Quote(context.Background(), cart)
    +\trequire.NoError(t, err)
    +
    +\t// VAT is charged on the discounted subtotal, never discounted itself.
    +\tassert.Equal(t, money.EUR("59.97"), q.Subtotal())
    +\tassert.Equal(t, money.EUR("11.39"), q.Tax())
    +}
    +
    +func TestPromoRoundsPerLine(t *testing.T) {
    +\tcart := fixtures.Cart(t, 19.99, 19.99, 19.99)
    +\tcart.Promo = promo.Percent(15)
    +\tassert.Equal(t, money.EUR("50.97"), pricing.Subtotal(cart))
    +}
    """

    static let promoTests = """
    $ go test ./internal/pricing/... -count=1 -v
    === RUN   TestPromoAppliesBeforeTaxOnSplitShipment
    --- PASS: TestPromoAppliesBeforeTaxOnSplitShipment (0.01s)
    === RUN   TestPromoRoundsPerLine
    --- PASS: TestPromoRoundsPerLine (0.00s)
    === RUN   TestQuoteSingleShipment
    --- PASS: TestQuoteSingleShipment (0.00s)
    ...
    ok  \tgithub.com/harborline/checkout-api/internal/pricing\t0.412s
    ok  \tgithub.com/harborline/checkout-api/internal/pricing/promo\t0.087s
    ok  \tgithub.com/harborline/checkout-api/internal/pricing/tax\t0.153s
    """

    // MARK: Use case 2: red pipeline, investigated by Codex

    func marketingSettlementTask(_ catalog: MarketingCatalog, _ ids: MarketingAttentionIDs, stage: MarketingStage) -> TaskRecord {
        let unit = catalog.settlement.failingCheck
        return marketingTask(MarketingTaskSpec(
            id: MarketingTaskIDs.settlement, type: .investigateCI, snapshot: catalog.settlement, attentionID: ids.settlementCI,
            check: unit, log: catalog.logs[unit.key.id],
            createdFrom: "Created from the failed job test:unit (Investigate with AI)", mapped: "~/Code/ledger",
            agent: "Codex CLI", runID: "run_3fa09e",
            investigating: "the JPY assertion in test_batch.py and Payout.to_wire",
            editing: "quantize payouts with the currency exponent",
            changedPaths: "ledger/settlement/payout.py, tests/settlement/test_batch.py",
            testCommand: "pytest tests/settlement -q", testsPassed: 37, testOutput: Self.settlementTests,
            diff: Self.settlementDiff, additions: 11, deletions: 2, files: 2,
            summary: "Payout.to_wire rounded every currency to two decimals. It now quantizes with the currency exponent "
                + "(JPY 0, EUR 2, BHD 3), and a parametrized test covers all three.",
            reply: nil, workingFor: 3, readyAfter: 4, readyAgo: 0.5
        ), stage: stage)
    }

    static let settlementDiff = """
    diff --git a/ledger/settlement/payout.py b/ledger/settlement/payout.py
    index 2b8e1f0..7c4d9a3 100644
    --- a/ledger/settlement/payout.py
    +++ b/ledger/settlement/payout.py
    @@ -1,2 +1,4 @@
     from dataclasses import dataclass
    -from decimal import Decimal
    +from decimal import ROUND_HALF_EVEN, Decimal
    +
    +from ledger.currency import currency_exponent
    @@ -41,6 +43,8 @@ class Payout:
         def to_wire(self) -> dict[str, str]:
    +        # JPY has no minor units and BHD has three: use the currency's exponent.
    +        quantum = Decimal(1).scaleb(-currency_exponent(self.currency))
             return {
                 "currency": self.currency,
    -            "amount": str(self.amount.quantize(Decimal("0.01"))),
    +            "amount": str(self.amount.quantize(quantum, ROUND_HALF_EVEN)),
                 "reference": self.reference,
             }
    diff --git a/tests/settlement/test_batch.py b/tests/settlement/test_batch.py
    index 5d0a7e3..c81f2b6 100644
    --- a/tests/settlement/test_batch.py
    +++ b/tests/settlement/test_batch.py
    @@ -58,1 +58,6 @@ def test_jpy_payout_has_no_minor_units(batch_factory):
         assert payout.to_wire()["amount"] == "125000"
    +
    +@pytest.mark.parametrize(("currency", "amount"), [("BHD", "12.345"), ("EUR", "99.90"), ("USD", "0.10")])
    +def test_payout_uses_currency_exponent(batch_factory, currency, amount):
    +    payout = settle(batch_factory(currencies=[currency])).payout_for(currency)
    +    assert payout.to_wire()["amount"] == amount
    """

    static let settlementTests = """
    $ pytest tests/settlement -q
    .....................................
    37 passed in 4.12s
    """

    // MARK: Use case 3: a reviewer question, answered and approved

    func marketingSavedCardTask(_ catalog: MarketingCatalog, _ ids: MarketingAttentionIDs, stage: MarketingStage) -> TaskRecord {
        let thread = catalog.savedCard.threads[0]
        return marketingTask(MarketingTaskSpec(
            id: MarketingTaskIDs.savedCard, type: .fixReview, snapshot: catalog.savedCard, attentionID: ids.savedCardQuestion, thread: thread,
            createdFrom: "Created from @aiko.t's question (Fix with AI)", mapped: "~/Code/mobile-app",
            agent: "Claude Code", runID: "run_c07b5d",
            investigating: "where the saved method is read and how the wallet syncs",
            editing: "only preselect a saved method the wallet still has",
            changedPaths: "Checkout/PaymentMethodStore.swift, CheckoutTests/PaymentMethodStoreTests.swift",
            testCommand: "swift test --filter CheckoutTests", testsPassed: 86, testOutput: Self.savedCardTests,
            diff: Self.savedCardDiff, additions: 13, deletions: 2, files: 2,
            summary: "The saved method is now checked against the wallet on load. If it was removed on another device, checkout "
                + "falls back to the default card instead of failing at Pay.",
            reply: "Good catch. On load we now check the saved method against the wallet and fall back to the default card if it was "
                + "removed, so Pay never starts with a stale method. Added a test for it.",
            readyAfter: 7, readyAgo: 12
        ), stage: stage)
    }

    static let savedCardDiff = """
    diff --git a/Checkout/PaymentMethodStore.swift b/Checkout/PaymentMethodStore.swift
    index 61d0e4b..a93c27f 100644
    --- a/Checkout/PaymentMethodStore.swift
    +++ b/Checkout/PaymentMethodStore.swift
    @@ -42,6 +42,8 @@ final class PaymentMethodStore {
         func preferredMethod() -> PaymentMethod? {
    -        if let id = defaults.string(forKey: Keys.lastMethodID) {
    -            return PaymentMethod(savedID: id)
    +        // Removed on another device? Then fall back to the wallet default.
    +        if let id = defaults.string(forKey: Keys.lastMethodID),
    +           let saved = wallet.methods.first(where: { $0.id == id }) {
    +            return saved
             }
             return wallet.defaultMethod
         }
    diff --git a/CheckoutTests/PaymentMethodStoreTests.swift b/CheckoutTests/PaymentMethodStoreTests.swift
    index 0c4f8e2..7b19d3a 100644
    --- a/CheckoutTests/PaymentMethodStoreTests.swift
    +++ b/CheckoutTests/PaymentMethodStoreTests.swift
    @@ -61,1 +61,10 @@ final class PaymentMethodStoreTests: XCTestCase {
         }
    +
    +    func testFallsBackWhenSavedCardWasRemoved() {
    +        let wallet = FakeWallet(methods: [.visaEndingIn4242], defaultMethod: .visaEndingIn4242)
    +        let store = PaymentMethodStore(wallet: wallet, defaults: .ephemeral)
    +        store.remember(.mastercardEndingIn5100)
    +        wallet.remove(.mastercardEndingIn5100) // removed on another device
    +
    +        XCTAssertEqual(store.preferredMethod(), .visaEndingIn4242)
    +    }
    """

    static let savedCardTests = """
    $ swift test --filter CheckoutTests
    Building for debugging...
    Build complete! (8.21s)
    Test Case '-[CheckoutTests.PaymentMethodStoreTests testFallsBackWhenSavedCardWasRemoved]' passed (0.004 seconds).
    Test Case '-[CheckoutTests.PaymentMethodStoreTests testRemembersLastMethod]' passed (0.002 seconds).
    ...
    \t Executed 86 tests, with 0 failures (0 unexpected) in 1.204 (1.311) seconds
    """

    // MARK: An agent at work (inbox breadth)

    func marketingFXTask(_ catalog: MarketingCatalog, _ ids: MarketingAttentionIDs) -> TaskRecord {
        marketingTask(MarketingTaskSpec(
            id: MarketingTaskIDs.fxBackfill, type: .fixReview, snapshot: catalog.fxBackfill, attentionID: ids.fxComment,
            thread: catalog.fxBackfill.threads[0], createdFrom: "Created from @joonho.lee's review comment (Fix now)",
            mapped: "~/Code/ledger", agent: "Claude Code", runID: "run_5e2a17",
            investigating: "the rates table and its unique constraints", editing: "upsert rates on (currency_pair, rate_date)",
            changedPaths: "ledger/fx/backfill.py, tests/fx/test_backfill.py", testCommand: "pytest tests/fx -q",
            testsPassed: 0, testOutput: "", diff: "", additions: 0, deletions: 0, files: 2, summary: "", reply: nil, workingFor: 9
        ), stage: .working)
    }
}
