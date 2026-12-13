import Foundation

/// Currency conversion plus optional VAT adjustment for menu/CLI price display.
///
/// Source amounts from provider APIs are treated as gross (incl. VAT). When `automaticallyDeductVAT` is enabled and
/// the display currency allows it (EUR only, see `DisplayCurrency.allowsVATDeduction`), displayed values are divided
/// by `1 + vatRatePercent/100`.
public struct DisplayPriceOptions: Sendable, Equatable {
    public var currency: DisplayCurrency
    /// VAT percentage (e.g. 19 for 19%). Clamped to 0...100.
    public var vatRatePercent: Double
    /// When true, deduct VAT from gross vendor prices to show net (ex-VAT) amounts.
    public var automaticallyDeductVAT: Bool

    public init(
        currency: DisplayCurrency,
        vatRatePercent: Double = 0,
        automaticallyDeductVAT: Bool = false
    ) {
        self.currency = currency
        self.vatRatePercent = Self.normalizeVATRate(vatRatePercent)
        self.automaticallyDeductVAT = automaticallyDeductVAT
    }

    public init(preferences: ProviderPreferences) {
        self.init(
            currency: preferences.displayCurrency,
            vatRatePercent: preferences.vatRatePercent,
            automaticallyDeductVAT: preferences.automaticallyDeductVAT
        )
    }

    public static func normalizeVATRate(_ value: Double) -> Double {
        min(100, max(0, value))
    }

    /// Same currency, VAT never deducted: for amounts the vendor grants rather than charges (e.g. promotional
    /// credits), which never included VAT.
    public var withoutVATDeduction: DisplayPriceOptions {
        var options = self
        options.automaticallyDeductVAT = false
        return options
    }

    public func amountForDisplay(grossAmount: Double) -> Double {
        guard self.currency.allowsVATDeduction == true else { return grossAmount }
        guard self.automaticallyDeductVAT == true, self.vatRatePercent > 0 else { return grossAmount }
        return grossAmount / (1 + vatRatePercent / 100)
    }

    public func formatConverted(
        amount: Double,
        from sourceCode: String,
        rate: Double = Pricing.usdToEUR
    ) -> String {
        let converted = CurrencyConverter.convert(amount: amount, from: sourceCode, to: currency, rate: rate)
        let display = amountForDisplay(grossAmount: converted.amount)
        return CurrencyConverter.format(amount: display, code: converted.code)
    }

    public func formatMinorUnits(
        _ cents: UInt64,
        from sourceCode: String,
        rate: Double = Pricing.usdToEUR
    ) -> String {
        formatConverted(amount: Double(cents) / 100.0, from: sourceCode, rate: rate)
    }

    /// Formats a monthly plan price. With EUR shown and a vendor euro price known, that VAT-inclusive price is used and
    /// VAT deduction applies. Otherwise the USD list price such as `$20/mo` is converted; US list prices exclude tax,
    /// so VAT is never deducted from them.
    public func formatPlanPrice(_ price: String, eurGross: Double?) -> String {
        if self.currency == .eur, let eurGross {
            return "\(CurrencyConverter.format(amount: self.amountForDisplay(grossAmount: eurGross), code: DisplayCurrency.eur.code))/mo"
        }
        guard price.hasSuffix("/mo") else { return price }
        let amountPart = price.dropLast(3).trimmingCharacters(in: CharacterSet(charactersIn: "$€£"))
        guard let amount = Double(amountPart) else { return price }
        return "\(self.withoutVATDeduction.formatConverted(amount: amount, from: "USD"))/mo"
    }
}
