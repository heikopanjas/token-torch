import Foundation

public enum CopilotQuotaProvider {
    static let usageURL = URL(string: "https://api.github.com/copilot_internal/user")!
    private static let client = HTTPClient()

    static let premiumInteractionsKey = "premium_interactions"

    /// Quota snapshot keys with meaningful usage meters (fixed display order).
    static let quotaGroupKeys = ["chat", "completions", Self.premiumInteractionsKey]

    public static func fetch(personalAccessToken: String) async throws -> SubscriptionQuotaReport {
        let token = try GitHubPersonalAccessToken.validateForCopilot(personalAccessToken)
        let headers = copilotHeaders(token: token)
        TokenTorchLog.copilot.info("Fetching Copilot quota (\(GitHubPersonalAccessToken.redactedSummary(token), privacy: .public))")

        let (data, http) = try await client.data(for: Self.usageURL, headers: headers)
        let response: CopilotUserResponse = try QuotaHTTP.parseQuotaResponse(
            data: data,
            statusCode: http.statusCode,
            operation: "Copilot quota",
            mapHTTPError: { statusCode, body in
                TokenTorchLog.copilot.error(
                    "Copilot quota HTTP \(statusCode, privacy: .public): \(Redaction.redactSecrets(body), privacy: .public)"
                )
                return TokenTorchError.message(
                    copilotHTTPError(statusCode: statusCode, body: body, token: token)
                )
            }
        )

        TokenTorchLog.copilot.info(
            "Copilot quota OK plan=\(response.copilotPlan ?? "nil", privacy: .public) sku=\(response.accessTypeSKU ?? "nil", privacy: .public)"
        )
        return mapUsage(response)
    }

    public static func mapUsage(_ response: CopilotUserResponse) -> SubscriptionQuotaReport {
        var report = SubscriptionQuotaReport(provider: "Copilot")
        report.planTier = PlanBranding.copilot(
            copilotPlan: response.copilotPlan,
            accessTypeSKU: response.accessTypeSKU
        )
        report.planPrice = PlanBranding.copilotPrice(
            copilotPlan: response.copilotPlan,
            accessTypeSKU: response.accessTypeSKU
        )

        // The windows' reset date; `assigned_date` is the persistent seat-assignment timestamp, not a quota boundary.
        let resetAt = Self.parseResetDate(response)

        var windows: [QuotaWindow] = []

        if let snapshots = response.quotaSnapshots {
            for key in quotaGroupKeys {
                guard let snapshot = snapshots[key], snapshot.unlimited == false else { continue }
                guard let window = mapSnapshot(key: key, snapshot: snapshot, resetAt: resetAt) else { continue }
                windows.append(window)
            }
        }

        report.windows = windows

        if windows.isEmpty == true {
            // Org-managed seats return only zero-entitlement placeholders, but still count the
            // user's own premium usage in `credits_used`.
            if let creditsUsed = response.quotaSnapshots?[Self.premiumInteractionsKey]?.creditsUsed, creditsUsed > 0 {
                report.notes = [QuotaNote(label: "AI Credits used", value: creditsUsed.formatted(.number.precision(.fractionLength(0 ... 2))))]
            }
            else {
                report.rawMessage = "Usage not exposed for this plan."
            }
        }

        return report
    }

    // MARK: - Models

    public struct CopilotUserResponse: Decodable, Sendable {
        public let copilotPlan: String?
        public let accessTypeSKU: String?
        public let assignedDate: String?
        public let quotaResetDate: String?
        public let quotaResetDateUTC: String?
        public let quotaSnapshots: [String: CopilotQuotaSnapshot]?

        enum CodingKeys: String, CodingKey {
            case copilotPlan = "copilot_plan"
            case accessTypeSKU = "access_type_sku"
            case assignedDate = "assigned_date"
            case quotaResetDate = "quota_reset_date"
            case quotaResetDateUTC = "quota_reset_date_utc"
            case quotaSnapshots = "quota_snapshots"
        }

        public init(
            copilotPlan: String? = nil,
            accessTypeSKU: String? = nil,
            assignedDate: String? = nil,
            quotaResetDate: String? = nil,
            quotaResetDateUTC: String? = nil,
            quotaSnapshots: [String: CopilotQuotaSnapshot]? = nil
        ) {
            self.copilotPlan = copilotPlan
            self.accessTypeSKU = accessTypeSKU
            self.assignedDate = assignedDate
            self.quotaResetDate = quotaResetDate
            self.quotaResetDateUTC = quotaResetDateUTC
            self.quotaSnapshots = quotaSnapshots
        }
    }

    public struct CopilotQuotaSnapshot: Decodable, Sendable {
        public let unlimited: Bool?
        public let entitlement: Int?
        public let remaining: Int?
        public let quotaRemaining: Double?
        public let percentRemaining: Double?
        public let overageCount: Int?
        public let overagePermitted: Bool?
        public let overageEntitlement: Int?
        public let creditsUsed: Double?

        enum CodingKeys: String, CodingKey {
            case unlimited
            case entitlement
            case remaining
            case quotaRemaining = "quota_remaining"
            case percentRemaining = "percent_remaining"
            case overageCount = "overage_count"
            case overagePermitted = "overage_permitted"
            case overageEntitlement = "overage_entitlement"
            case creditsUsed = "credits_used"
        }

        public init(
            unlimited: Bool? = nil,
            entitlement: Int? = nil,
            remaining: Int? = nil,
            quotaRemaining: Double? = nil,
            percentRemaining: Double? = nil,
            overageCount: Int? = nil,
            overagePermitted: Bool? = nil,
            overageEntitlement: Int? = nil,
            creditsUsed: Double? = nil
        ) {
            self.unlimited = unlimited
            self.entitlement = entitlement
            self.remaining = remaining
            self.quotaRemaining = quotaRemaining
            self.percentRemaining = percentRemaining
            self.overageCount = overageCount
            self.overagePermitted = overagePermitted
            self.overageEntitlement = overageEntitlement
            self.creditsUsed = creditsUsed
        }
    }

    // MARK: - Private

    private static func copilotHeaders(token: String) -> [String: String] {
        return HTTPHeaders.bearerJSON(
            token: token,
            extra: [
                "Editor-Version": "vscode/1.96.2",
                "Editor-Plugin-Version": "copilot-chat/0.26.7",
                "User-Agent": "GitHubCopilotChat/0.26.7",
                "X-Github-Api-Version": "2025-04-01"
            ]
        )
    }

    private static func copilotHTTPError(statusCode: Int, body: String, token: String) -> String {
        let redacted = Redaction.redactSecrets(body)
        let githubMessage = parseGitHubMessage(body)
        var lines = ["Copilot usage request failed (HTTP \(statusCode))"]
        if let githubMessage, githubMessage.isEmpty == false {
            lines.append(githubMessage)
        }
        else if redacted.isEmpty == false {
            lines.append(redacted)
        }

        if statusCode == 401 {
            switch GitHubPersonalAccessToken.classify(token) {
                case .classic:
                    lines.append(
                        "Classic PATs (ghp_…) are rejected. Use a fine-grained PAT (github_pat_…) with Account permission “Copilot requests”."
                    )
                case .fineGrained, .oauth, .unknown:
                    lines.append(
                        "Check that the token is valid, not expired, and has Account permission “Copilot requests” (Read-only) on your personal account."
                    )
            }
        }

        return lines.joined(separator: " ")
    }

    private static func parseGitHubMessage(_ body: String) -> String? {
        guard
            let data = body.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json["message"] as? String
    }

    private static func parseResetDate(_ response: CopilotUserResponse) -> Date? {
        if let utc = response.quotaResetDateUTC.flatMap(QuotaHelpers.parseRFC3339UTC) { return utc }
        if let date = response.quotaResetDate {
            return QuotaHelpers.parseRFC3339UTC("\(date)T00:00:00Z")
        }
        return nil
    }

    static func snapshotUsedPercent(_ snapshot: CopilotQuotaSnapshot) -> Double? {
        guard snapshot.unlimited == false else { return nil }
        // A zero entitlement is a placeholder with no cap, so it has no share to show. The Free plan's
        // `premium_interactions` reports `percent_remaining` 0 here, which would otherwise read as 100% used.
        guard snapshot.entitlement != 0 else { return nil }
        if let pctRemaining = snapshot.percentRemaining {
            return ((100 - pctRemaining) * 10).rounded() / 10
        }
        guard let entitlement = snapshot.entitlement else { return nil }
        let used = entitlement - (snapshot.remaining ?? 0)
        return max(0, min(100, Double(used) / Double(entitlement) * 100))
    }

    private static func mapSnapshot(
        key: String,
        snapshot: CopilotQuotaSnapshot,
        resetAt: Date?
    ) -> QuotaWindow? {
        guard let usedPercent = snapshotUsedPercent(snapshot) else { return nil }
        return QuotaWindow(
            label: snapshotLabel(for: key),
            usedPercent: usedPercent,
            resetsAt: resetAt,
            entitlement: snapshot.entitlement,
            remaining: snapshot.remaining,
            quotaRemaining: snapshot.quotaRemaining,
            percentRemaining: snapshot.percentRemaining,
            overageCount: snapshot.overageCount,
            overagePermitted: snapshot.overagePermitted,
            overageEntitlement: snapshot.overageEntitlement
        )
    }

    private static func snapshotLabel(for key: String) -> String {
        switch key {
            case "chat": CopilotQuotaLabels.chatWindowLabel
            case "completions": CopilotQuotaLabels.completionsWindowLabel
            case Self.premiumInteractionsKey: CopilotQuotaLabels.monthlyWindowLabel
            default: key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}
