import Foundation

public enum CodexQuotaProvider {
    private static let client = HTTPClient()
    static let usageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    /// Lists each reset credit with its expiry; the usage response carries only the count. Never call its
    /// `/consume` sibling, which spends a credit.
    static let resetCreditsURL = URL(string: "https://chatgpt.com/backend-api/wham/rate-limit-reset-credits")!
    /// The list only adds a caption, so a slow answer must not hold up the refresh.
    private static let resetCreditsTimeout: TimeInterval = 10
    private static let availableCreditStatus = "available"
    private static let fiveHourWindowSeconds: Int64 = 18_000
    private static let sevenDayWindowSeconds: Int64 = 604_800

    private enum RateWindowKind {
        case fiveHour
        case sevenDay
    }

    private struct RateWindowCandidate {
        let window: RateLimitWindow
        let fallbackKind: RateWindowKind
    }

    public static func fetch(interactive: Bool = false) async throws -> SubscriptionQuotaReport {
        return try await QuotaHTTP.fetchSubscriptionQuota(
            providerID: .codex,
            interactive: interactive,
            loadSession: VendorCredentialsReader.loadCodexSession,
            fetchUsage: Self.fetchUsage
        )
    }

    private static func fetchUsage(session: OAuthSession) async throws -> SubscriptionQuotaReport {
        var headers = HTTPHeaders.bearerJSON(token: session.accessToken)
        if let accountID = session.accountID {
            headers["ChatGPT-Account-Id"] = accountID
        }
        let response: ChatGptUsageResponse = try await client.getJSON(url: Self.usageURL, headers: headers)
        guard let availableCount = response.rateLimitResetCredits?.availableCount, availableCount > 0 else {
            return Self.mapUsage(response)
        }
        // Optional detail: without it the row just has no expiry caption.
        let resetCredits: ResetCreditList? = try? await Self.client.getJSON(
            url: Self.resetCreditsURL, headers: headers, timeout: Self.resetCreditsTimeout
        )
        return Self.mapUsage(response, resetCredits: resetCredits)
    }

    public struct RateLimitWindow: Decodable {
        let usedPercent: Double
        let resetAt: Int64
        let limitWindowSeconds: Int64?

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case resetAt = "reset_at"
            case limitWindowSeconds = "limit_window_seconds"
        }
    }

    struct RateLimitPair: Decodable {
        let allowed: Bool?
        let limitReached: Bool?
        let primaryWindow: RateLimitWindow?
        let secondaryWindow: RateLimitWindow?

        enum CodingKeys: String, CodingKey {
            case allowed
            case limitReached = "limit_reached"
            case primaryWindow = "primary_window"
            case secondaryWindow = "secondary_window"
        }
    }

    struct AdditionalRateLimit: Decodable {
        let limitName: String?
        let meteredFeature: String?
        let rateLimit: RateLimitPair?

        enum CodingKeys: String, CodingKey {
            case limitName = "limit_name"
            case meteredFeature = "metered_feature"
            case rateLimit = "rate_limit"
        }
    }

    /// Monthly budget of a Business or Enterprise seat, which has no 5-hour or 7-day windows.
    struct SpendLimit: Decodable {
        let usedPercent: Double
        let resetAt: Int64?

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case resetAt = "reset_at"
        }
    }

    struct SpendControl: Decodable {
        let reached: Bool?
        let individualLimit: SpendLimit?

        enum CodingKeys: String, CodingKey {
            case reached
            case individualLimit = "individual_limit"
        }
    }

    struct ChatGptCredits: Decodable {
        let hasCredits: Bool?
        let unlimited: Bool?
        let overageLimitReached: Bool?
        let balance: BalanceValue?

        enum CodingKeys: String, CodingKey {
            case hasCredits = "has_credits"
            case unlimited
            case overageLimitReached = "overage_limit_reached"
            case balance
        }
    }

    struct ModelAvailability: Decodable {
        let available: Bool?
        /// Undocumented shape (only seen as null); parsed as RFC 3339 text or epoch seconds.
        let availableAt: JSONValue?
        let creditsWouldEnable: Bool?

        enum CodingKeys: String, CodingKey {
            case available
            case availableAt = "available_at"
            case creditsWouldEnable = "credits_would_enable"
        }
    }

    struct RateLimitResetCredits: Decodable {
        let availableCount: Int?
        /// Undocumented; can be lower than `availableCount` (e.g. 0 of 3 while no limit is reached).
        let applicableAvailableCount: Int?

        enum CodingKeys: String, CodingKey {
            case availableCount = "available_count"
            case applicableAvailableCount = "applicable_available_count"
        }
    }

    struct ResetCredit: Decodable {
        let status: String?
        /// RFC 3339; null for a credit that does not expire.
        let expiresAt: String?

        enum CodingKeys: String, CodingKey {
            case status
            case expiresAt = "expires_at"
        }
    }

    /// Response of `resetCreditsURL`.
    public struct ResetCreditList: Decodable {
        let availableCount: Int?
        let credits: [ResetCredit]?

        enum CodingKeys: String, CodingKey {
            case availableCount = "available_count"
            case credits
        }
    }

    enum BalanceValue: Decodable {
        case double(Double)
        case string(String)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Double.self) {
                self = .double(value)
            }
            else if let value = try? container.decode(String.self), let parsed = Double(value) {
                self = .double(parsed)
            }
            else if let value = try? container.decode(String.self) {
                self = .string(value)
            }
            else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid balance")
            }
        }

        var doubleValue: Double? {
            switch self {
                case .double(let value): value
                case .string(let text): Double(text)
            }
        }
    }

    public struct ChatGptUsageResponse: Decodable {
        let planType: String?
        let rateLimit: RateLimitPair?
        let codeReviewRateLimit: RateLimitPair?
        let additionalRateLimits: [AdditionalRateLimit]?
        let credits: ChatGptCredits?
        let spendControl: SpendControl?
        /// An object such as `{"type": "rate_limit_reached"}`; also accepts plain text like `primary`.
        let rateLimitReachedType: JSONValue?
        let rateLimitResetCredits: RateLimitResetCredits?
        let promo: JSONValue?
        let modelUsage: [String: ModelAvailability]?

        enum CodingKeys: String, CodingKey {
            case planType = "plan_type"
            case rateLimit = "rate_limit"
            case codeReviewRateLimit = "code_review_rate_limit"
            case additionalRateLimits = "additional_rate_limits"
            case credits
            case spendControl = "spend_control"
            case rateLimitReachedType = "rate_limit_reached_type"
            case rateLimitResetCredits = "rate_limit_reset_credits"
            case promo
            case modelUsage = "model_usage"
        }
    }

    public static func mapUsage(
        _ response: ChatGptUsageResponse, resetCredits: ResetCreditList? = nil, now: Date = Date()
    ) -> SubscriptionQuotaReport {
        var report = SubscriptionQuotaReport.forProvider("Codex")
        report.planTier = PlanBranding.chatGPT(response.planType)
        report.planPrice = PlanBranding.chatGPTPrice(response.planType)
        report.planPriceEURGross = PlanBranding.chatGPTPriceEUR(response.planType)

        var windows: [QuotaWindow] = []
        if let rateLimit = response.rateLimit {
            windows.append(
                contentsOf: Self.classifiedRateWindows(
                    rateLimit,
                    labels: (fiveHour: "5-hour window", sevenDay: "7-day window")
                )
            )
        }
        if let review = response.codeReviewRateLimit {
            windows.append(
                contentsOf: Self.classifiedRateWindows(
                    review,
                    labels: (fiveHour: "Code review (5h)", sevenDay: "Code review (7d)")
                )
            )
        }
        if let limit = response.spendControl?.individualLimit {
            QuotaHelpers.pushWindow(
                &windows,
                label: "Spend limit",
                usedPercent: limit.usedPercent,
                resetsAt: limit.resetAt.map(QuotaHelpers.parseUnixSecsUTC),
                skipIfEmpty: false
            )
        }
        report.windows = windows

        var additional: [QuotaWindow] = []
        for limit in response.additionalRateLimits ?? [] {
            let name = limit.limitName ?? "Additional"
            if let rateLimit = limit.rateLimit {
                additional.append(
                    contentsOf: Self.classifiedRateWindows(
                        rateLimit,
                        labels: (fiveHour: "\(name) (5h)", sevenDay: "\(name) (7d)")
                    )
                )
            }
        }
        report.additionalWindows = additional

        // D7: only surface status flags when they signal a non-default, actionable state.
        var notes: [QuotaNote] = []
        if response.rateLimit?.allowed == false {
            notes.append(QuotaNote(label: "Rate limited", value: "yes"))
        }
        if response.rateLimit?.limitReached == true {
            notes.append(QuotaNote(label: "Limit reached", value: "yes"))
        }
        if let type = Self.reachedType(response.rateLimitReachedType) {
            notes.append(
                QuotaNote(
                    label: "Rate limit type",
                    value: Self.friendlyReachedType(type, rateLimit: response.rateLimit)
                )
            )
        }
        if response.credits?.unlimited == true {
            notes.append(QuotaNote(label: "Unlimited credits", value: "yes"))
        }
        if response.credits?.overageLimitReached == true {
            notes.append(QuotaNote(label: "Overage limit reached", value: "yes"))
        }
        if response.spendControl?.reached == true {
            notes.append(QuotaNote(label: "Spend control reached", value: "yes"))
        }
        // Extra usage goes right before the resets, the same order as Claude.
        if let credits = response.credits, let note = Self.extraUsageNote(credits) {
            notes.append(note)
        }
        if let summary = response.rateLimitResetCredits,
            let availableCount = summary.availableCount,
            let note = QuotaHelpers.rateLimitResetsNote(
                available: availableCount,
                usableNow: summary.applicableAvailableCount,
                expiresAt: Self.soonestResetExpiry(resetCredits, availableCount: availableCount, now: now)
            )
        {
            notes.append(note)
        }
        // `model_usage` lists only gated models (e.g. GPT-6 Astra), not the regular lineup, so the row says
        // "Additional" to avoid implying that unlisted models are unavailable.
        let models = (response.modelUsage ?? [:]).sorted(by: { $0.key < $1.key })
        let availableModels = models.filter { $0.value.available == true }.map(\.key)
        var modelNotes: [QuotaNote] = []
        if availableModels.isEmpty == false {
            modelNotes.append(QuotaNote(label: "Additional models", value: availableModels.joined(separator: ", ")))
        }
        for (model, availability) in models {
            if let note = Self.modelUnavailableNote(model: model, availability: availability) {
                modelNotes.append(note)
            }
        }
        report.additionalModelNotes = modelNotes
        if let promo = response.promo, promo.isEmpty == false {
            for leaf in promo.flattenedScalars(prefix: "promo") {
                notes.append(QuotaNote(label: leaf.label, value: leaf.value))
            }
        }
        report.notes = notes
        return report
    }

    /// The next expiry among the unspent reset credits. A list whose count disagrees with the usage response is
    /// ignored, because a credit was granted or spent between the two requests.
    private static func soonestResetExpiry(_ list: ResetCreditList?, availableCount: Int, now: Date) -> Date? {
        guard let list, list.availableCount == availableCount else { return nil }
        return (list.credits ?? [])
            .filter { $0.status == Self.availableCreditStatus }
            .compactMap { $0.expiresAt.flatMap(QuotaHelpers.parseRFC3339UTC) }
            .filter { $0 > now }
            .min()
    }

    /// `credits.balance` is a credit count, shown as-is: the API gives no money value, and a fixed per-credit rate
    /// would drift and raise VAT questions. The API has no on/off flag, so `has_credits` false reads as `disabled`.
    private static func extraUsageNote(_ credits: ChatGptCredits) -> QuotaNote? {
        guard credits.hasCredits == true else {
            return QuotaNote(label: QuotaHelpers.extraUsageLabel, value: "disabled")
        }
        guard let balance = credits.balance?.doubleValue, balance >= 0 else { return nil }
        let wholeCredits = Int(balance.rounded(.down))
        let unit = (wholeCredits == 1) ? "credit" : "credits"
        return QuotaNote(label: QuotaHelpers.extraUsageLabel, value: "\(wholeCredits) \(unit)")
    }

    /// Only a model that is currently locked is worth a row, e.g. `unavailable until 2026-10-22`.
    private static func modelUnavailableNote(model: String, availability: ModelAvailability) -> QuotaNote? {
        guard availability.available == false else { return nil }
        var value = "unavailable"
        if let availableAt = Self.parseAvailableAt(availability.availableAt) {
            value += " until \(QuotaHelpers.formattedNoteDate(availableAt))"
        }
        if availability.creditsWouldEnable == true {
            value += ", credits would unlock it"
        }
        return QuotaNote(label: model, value: value)
    }

    private static func parseAvailableAt(_ value: JSONValue?) -> Date? {
        switch value {
            case .string(let text):
                return QuotaHelpers.parseRFC3339UTC(text)
            case .number(let seconds):
                return Date(timeIntervalSince1970: seconds)
            default:
                return nil
        }
    }

    private static func reachedType(_ value: JSONValue?) -> String? {
        switch value {
            case .string(let text):
                return text
            case .object(let fields):
                return Self.reachedType(fields["type"])
            default:
                return nil
        }
    }

    private static func friendlyReachedType(_ type: String, rateLimit: RateLimitPair?) -> String {
        switch type {
            case "primary":
                return Self.rateLimitTypeLabel(
                    window: rateLimit?.primaryWindow,
                    fallbackKind: .fiveHour
                )
            case "secondary":
                return Self.rateLimitTypeLabel(
                    window: rateLimit?.secondaryWindow,
                    fallbackKind: .sevenDay
                )
            case "rate_limit_reached":
                return "plan limit"
            case "workspace_owner_credits_depleted", "workspace_member_credits_depleted":
                return "workspace credits used up"
            case "workspace_owner_usage_limit_reached", "workspace_member_usage_limit_reached":
                return "workspace usage limit"
            default:
                return type.replacingOccurrences(of: "_", with: " ")
        }
    }

    /// Codex can move a temporarily sole weekly limit into `primary_window`, so explicit
    /// durations take precedence over slot position. Unknown durations keep the legacy fallback.
    private static func classifiedRateWindows(
        _ rateLimit: RateLimitPair,
        labels: (fiveHour: String, sevenDay: String)
    ) -> [QuotaWindow] {
        let candidates = [
            rateLimit.primaryWindow.map {
                RateWindowCandidate(window: $0, fallbackKind: .fiveHour)
            },
            rateLimit.secondaryWindow.map {
                RateWindowCandidate(window: $0, fallbackKind: .sevenDay)
            }
        ].compactMap { $0 }
        var windows: [QuotaWindow] = []
        Self.pushRateWindow(
            &windows,
            label: labels.fiveHour,
            window: Self.rateWindowCandidate(kind: .fiveHour, candidates: candidates)
        )
        Self.pushRateWindow(
            &windows,
            label: labels.sevenDay,
            window: Self.rateWindowCandidate(kind: .sevenDay, candidates: candidates)
        )
        return windows
    }

    private static func rateWindowCandidate(
        kind: RateWindowKind,
        candidates: [RateWindowCandidate]
    ) -> RateLimitWindow? {
        if let exact = candidates.first(where: { Self.exactRateWindowKind($0.window) == kind }) {
            return exact.window
        }
        return candidates.first(where: {
            return Self.exactRateWindowKind($0.window) == nil && $0.fallbackKind == kind
        })?.window
    }

    private static func exactRateWindowKind(_ window: RateLimitWindow) -> RateWindowKind? {
        switch window.limitWindowSeconds {
            case Self.fiveHourWindowSeconds:
                return .fiveHour
            case Self.sevenDayWindowSeconds:
                return .sevenDay
            default:
                return nil
        }
    }

    private static func rateLimitTypeLabel(
        window: RateLimitWindow?,
        fallbackKind: RateWindowKind
    ) -> String {
        let kind = window.flatMap(Self.exactRateWindowKind) ?? fallbackKind
        switch kind {
            case .fiveHour:
                return "5-hour limit"
            case .sevenDay:
                return "weekly limit"
        }
    }

    private static func pushRateWindow(_ windows: inout [QuotaWindow], label: String, window: RateLimitWindow?) {
        guard let window else { return }
        QuotaHelpers.pushWindow(
            &windows,
            label: label,
            usedPercent: window.usedPercent,
            resetsAt: QuotaHelpers.parseUnixSecsUTC(window.resetAt),
            skipIfEmpty: false
        )
    }
}
