import Foundation

public enum AnthropicOrgProvider {
    private static let baseURL = "https://api.anthropic.com/v1"
    private static let client = HTTPClient()

    public static func listWorkspaces(
        adminKey: String,
        pageCallback: ((Int) -> Void)? = nil
    ) async throws -> [AnthropicWorkspace] {
        let headers = Self.anthropicHeaders(adminKey: adminKey)
        var all: [AnthropicWorkspace] = []
        let listURL = URL(string: "\(Self.baseURL)/organizations/workspaces")!

        typealias Page = CursorPage<AnthropicWorkspace>

        try await Self.client.paginateCursor(
            baseURL: listURL,
            limit: 1000,
            cursorParam: "after_id",
            headers: headers,
            onPage: { (page: Page, _) in
                all.append(contentsOf: page.data)
                return (page.hasMore, page.lastID)
            },
            pageCallback: pageCallback
        )
        return all
    }

    /// One `cost_report` line item, grouped by `description` and `workspace_id`.
    struct CostResult: Decodable {
        /// Billed amount in US cents (the API sends a decimal string).
        let amountCents: Double
        let model: String?
        let description: String?
        let workspaceID: String?

        enum CodingKeys: String, CodingKey {
            case amountCents = "amount"
            case model
            case description
            case workspaceID = "workspace_id"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.amountCents = try FlexibleDoubleDecoding.decode(from: container, forKey: .amountCents)
            self.model = try container.decodeIfPresent(String.self, forKey: .model)
            self.description = try container.decodeIfPresent(String.self, forKey: .description)
            self.workspaceID = try container.decodeIfPresent(String.self, forKey: .workspaceID)
        }
    }

    struct CostBucket: Decodable {
        let results: [CostResult]
    }

    struct CostPage: Decodable {
        let data: [CostBucket]
        let hasMore: Bool
        let nextPage: String?

        enum CodingKeys: String, CodingKey {
            case data
            case hasMore = "has_more"
            case nextPage = "next_page"
        }
    }

    /// Reads billed USD from the Admin API `cost_report`, one row per model. Non-token costs (web search, code
    /// execution, sessions) carry no model and keep their description as label.
    ///
    /// The API cuts `ending_at` back to the start of the current UTC day and answers 400 when that leaves an empty
    /// range, so a period without a finished day (the first of the month) returns early without a request.
    public static func fetchOrgReport(
        adminKey: String,
        startDate: String,
        endDate: String?,
        workspaceID: String?,
        now: Date = Date(),
        pageCallback: ((Int) -> Void)? = nil
    ) async throws -> OrgUsageReport {
        let scope = workspaceID ?? "organization"
        var report = OrgUsageReport(provider: "Anthropic", scopeLabel: scope, startDate: startDate, endDate: endDate)

        let startingAt = try DateRange.startToRFC3339(start: startDate)
        guard DateRange.hasCompletedDay(since: startDate, now: now) == true else {
            report.isAwaitingFirstDay = true
            return report
        }
        var costURL = "\(Self.baseURL)/organizations/cost_report?starting_at=\(startingAt)&group_by[]=description&group_by[]=workspace_id&limit=31"
        if let endDate {
            let endingAt = try DateRange.inclusiveEndToRFC3339(end: endDate)
            costURL += "&ending_at=\(endingAt)"
        }

        var results: [CostResult] = []
        try await Self.client.paginateNextToken(
            urlBuilder: { token in
                return OrgPagination.appendPageToken(token, to: costURL)
            },
            headers: Self.anthropicHeaders(adminKey: adminKey),
            onPage: { (page: CostPage, _) in
                for bucket in page.data {
                    results.append(contentsOf: bucket.results)
                }
                return (page.hasMore, page.nextPage)
            },
            pageCallback: pageCallback
        )

        var grandUSD = 0.0
        for (label, usd) in Self.aggregateCosts(results, workspaceID: workspaceID).sorted(by: { $0.value > $1.value }) {
            grandUSD += usd
            report.costRows.append(OrgCostRow.fromUSD(label: label, usd: usd))
        }
        report.grandTotalUSD = grandUSD
        report.grandTotalEUR = grandUSD * Pricing.usdToEUR
        return report
    }

    /// Sums positive USD amounts per label (`model`, else `description`) for the requested workspace scope:
    /// nil is the whole organization, `default` the default workspace (null `workspace_id`), anything else an exact ID.
    static func aggregateCosts(_ results: [CostResult], workspaceID: String?) -> [String: Double] {
        let filter = workspaceID.flatMap(ScopeFilter.fromCLIID)
        var totals: [String: Double] = [:]
        for result in results {
            if workspaceID != nil {
                guard result.workspaceID == filter else { continue }
            }
            let usd = result.amountCents / 100
            guard usd > 0, let label = result.model ?? result.description else { continue }
            totals[label, default: 0] += usd
        }
        return totals
    }

    private static func anthropicHeaders(adminKey: String) -> [String: String] {
        return [
            "x-api-key": adminKey,
            "anthropic-version": "2023-06-01",
            "Content-Type": "application/json"
        ]
    }
}
