import Foundation

/// Maps raw provider plan codes to their official marketing brand names.
///
/// No provider API returns the brand name directly: ChatGPT's `/wham/usage` reports `plan_type`
/// codes (`go`, `plus`, `pro`, `prolite`, ...) and Claude exposes only `subscriptionType` /
/// `rateLimitTier` from local credentials. This is the same client-side mapping approach used by
/// Codex CLI and CodexBar, with a safe fallback for unrecognised codes.
public enum PlanBranding {
    /// ChatGPT `plan_type` code -> brand name (Go / Plus / Pro 100 / Pro 200 / ...). The Pro tiers carry OpenAI's
    /// current price-based names, not the older usage-multiplier names (`prolite` was "Pro Lite").
    public static func chatGPT(_ planType: String?) -> String? {
        guard let raw = planType?.lowercased(), raw.isEmpty == false else { return planType }
        switch raw {
            case "free", "guest": return "Free"
            case "go": return "Go"
            case "plus": return "Plus"
            case "prolite": return "Pro 100"
            case "pro": return "Pro 200"
            case "promax": return "Pro 500"
            case "team", "free_workspace": return "Team"
            case "self_serve_business_prolite": return "Business Premium"
            case "business", "self_serve_business_usage_based", "enterprise_cbp_usage_based": return "Business"
            case "enterprise": return "Enterprise"
            case "edu", "education", "k12": return "Education"
            default: return raw.capitalized
        }
    }

    /// Claude `subscriptionType` (+ optional `rateLimitTier`) -> brand name (Pro / Max / Ultra / ...). Anthropic renamed
    /// Max 5x to Max and Max 20x to Ultra on 2026-10-30; the tier still carries the old multiplier.
    public static func claude(subscriptionType: String?, rateLimitTier: String?) -> String? {
        guard let raw = subscriptionType?.lowercased(), raw.isEmpty == false else { return subscriptionType }
        switch Self.claudeIndividualPlan(subscriptionType: raw, rateLimitTier: rateLimitTier) {
            case .max: return "Max"
            case .ultra: return "Ultra"
            case nil: break
        }
        switch raw {
            case "pro": return "Pro"
            case "team": return "Team"
            case "enterprise": return "Enterprise"
            default: return raw.capitalized
        }
    }

    /// ChatGPT `plan_type` code -> fixed monthly USD list price (or nil for free/per-seat/custom tiers).
    public static func chatGPTPrice(_ planType: String?) -> String? {
        return Self.chatGPTListPrice(planType)?.usdLabel
    }

    /// ChatGPT `plan_type` code -> OpenAI's monthly euro list price, VAT included (or nil).
    public static func chatGPTPriceEUR(_ planType: String?) -> Double? {
        return Self.chatGPTListPrice(planType)?.eurGross
    }

    /// Claude `subscriptionType` (+ optional `rateLimitTier`) -> fixed monthly USD list price (or nil). A `max` plan
    /// without a recognized tier has no price: it can't be told apart from a not yet migrated Ultra account.
    public static func claudePrice(subscriptionType: String?, rateLimitTier: String?) -> String? {
        return Self.claudeListPrice(subscriptionType: subscriptionType, rateLimitTier: rateLimitTier)?.usdLabel
    }

    /// Claude `subscriptionType` (+ optional `rateLimitTier`) -> Anthropic's monthly euro list price, VAT included (or nil).
    public static func claudePriceEUR(subscriptionType: String?, rateLimitTier: String?) -> Double? {
        return Self.claudeListPrice(subscriptionType: subscriptionType, rateLimitTier: rateLimitTier)?.eurGross
    }

    /// A plan's monthly list prices. The USD price is the US list price, which excludes tax. The euro price is the
    /// vendor's own price from its German web pricing page, 19% VAT included; it is not a conversion of the USD price
    /// and differs from App Store prices.
    private struct ListPrice {
        let usd: Int
        let eurGross: Double

        var usdLabel: String {
            return "$\(self.usd)/mo"
        }
    }

    /// OpenAI euro prices: chatgpt.com/pricing for Germany, VAT included (checked 2026-12-13).
    private static func chatGPTListPrice(_ planType: String?) -> ListPrice? {
        switch planType?.lowercased() {
            case "go": return ListPrice(usd: 8, eurGross: 8)
            case "plus": return ListPrice(usd: 20, eurGross: 23)
            case "prolite": return ListPrice(usd: 100, eurGross: 103)
            case "pro": return ListPrice(usd: 200, eurGross: 229)
            case "promax": return ListPrice(usd: 500, eurGross: 510)
            default: return nil
        }
    }

    /// Anthropic euro prices: claude.com/pricing for Germany, €18 / €90 / €180 net plus 19% VAT (checked 2026-12-13).
    private static func claudeListPrice(subscriptionType: String?, rateLimitTier: String?) -> ListPrice? {
        let raw = subscriptionType?.lowercased()
        switch Self.claudeIndividualPlan(subscriptionType: raw, rateLimitTier: rateLimitTier) {
            case .ultra: return ListPrice(usd: 200, eurGross: 214.20)
            case .max: return rateLimitTier?.lowercased().contains("5x") == true ? ListPrice(usd: 100, eurGross: 107.10) : nil
            case nil: return raw == "pro" ? ListPrice(usd: 20, eurGross: 21.42) : nil
        }
    }

    /// GitHub `copilot_plan` (+ optional `access_type_sku`) -> brand name (Free / Pro / Max / ...).
    public static func copilot(copilotPlan: String?, accessTypeSKU: String?) -> String? {
        switch Self.copilotPlan(copilotPlan: copilotPlan, accessTypeSKU: accessTypeSKU) {
            case .free: return "Free"
            case .student: return "Student"
            case .pro: return "Pro"
            case .proPlus: return "Pro+"
            case .max: return "Max"
            case .business: return "Business"
            case .enterprise: return "Enterprise"
            case nil: break
        }
        guard let plan = copilotPlan?.lowercased(), plan.isEmpty == false else { return copilotPlan }
        return plan.capitalized
    }

    /// GitHub Copilot -> fixed monthly USD list price (or nil for Free / Student / unknown).
    public static func copilotPrice(copilotPlan: String?, accessTypeSKU: String?) -> String? {
        switch Self.copilotPlan(copilotPlan: copilotPlan, accessTypeSKU: accessTypeSKU) {
            case .pro: return "$10/mo"
            case .proPlus: return "$39/mo"
            case .max: return "$100/mo"
            case .business: return "$19/mo"
            case .enterprise: return "$39/mo"
            case .free, .student, nil: return nil
        }
    }

    /// GitHub Copilot's plans.
    private enum CopilotPlan {
        case free
        case student
        case pro
        case proPlus
        case max
        case business
        case enterprise
    }

    /// Resolves the plan from `copilot_plan` and `access_type_sku`. GitHub reports `individual` for both Free and Pro,
    /// so that code says nothing on its own and the SKU decides. `individual_pro` is Pro+, not Pro.
    private static func copilotPlan(copilotPlan: String?, accessTypeSKU: String?) -> CopilotPlan? {
        let sku = accessTypeSKU?.lowercased()
        if sku == "free_limited_copilot" { return .free }
        switch copilotPlan?.lowercased() {
            case "free": return .free
            case "student": return .student
            case "pro": return .pro
            case "pro_plus", "individual_pro_plus", "pro+", "individual_pro": return .proPlus
            case "individual_max": return .max
            case "business": return .business
            case "enterprise": return .enterprise
            case "individual", "", nil: break
            default: return nil
        }
        switch sku {
            case "free_educational_quota": return .student
            case "monthly_subscriber_quota", "yearly_subscriber_quota": return .pro
            case "plus_monthly_subscriber_quota", "plus_yearly_subscriber_quota": return .proPlus
            case "max_monthly_subscriber_quota": return .max
            default: return nil
        }
    }

    /// Claude's paid individual tiers above Pro.
    private enum ClaudeIndividualPlan {
        case max
        case ultra
    }

    /// Resolves Max vs Ultra from a lowercased `subscriptionType` and a `rateLimitTier` such as `default_claude_max_20x`.
    /// Credentials issued before the rename keep `max` with the `20x` tier, so that tier reads as Ultra.
    private static func claudeIndividualPlan(subscriptionType: String?, rateLimitTier: String?) -> ClaudeIndividualPlan? {
        switch subscriptionType {
            case "ultra": return .ultra
            case "max":
                let tier = rateLimitTier?.lowercased() ?? ""
                return (tier.contains("ultra") || tier.contains("20x")) == true ? .ultra : .max
            default: return nil
        }
    }
}
