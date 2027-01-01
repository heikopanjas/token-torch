import Foundation

public enum QuotaAuthPolicy: Sendable {
    case strict
    case standard
    case extended
}

public enum QuotaHTTP {
    private static func containsHTTPStatus(_ message: String, code: Int) -> Bool {
        message.contains("(\(code))") || message.contains("(\(code) ")
    }

    public static func isQuotaAuthError(_ error: Error, policy: QuotaAuthPolicy) -> Bool {
        let msg = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
        if containsHTTPStatus(msg, code: 401) || msg.contains("authentication_error") { return true }
        switch policy {
            case .strict:
                return false
            case .standard:
                return containsHTTPStatus(msg, code: 403) || msg.contains("token refresh")
            case .extended:
                return containsHTTPStatus(msg, code: 403) || msg.contains("token refresh") || msg.contains("expired")
        }
    }

    public static func isQuotaRateLimitError(_ error: Error) -> Bool {
        let msg = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
        return msg.contains("429") || msg.contains("rate_limit")
    }

    /// Fails fast for a session whose access token is already expired.
    ///
    /// Token Torch is read-only and never refreshes vendor tokens, so calling the usage API with an
    /// expired token only yields a 401 (and the retry churn can trigger a 429). Surface the precise
    /// re-login message up front instead.
    public static func requireUsableSession(_ session: OAuthSession, provider: String, vendorAction: String) throws {
        guard VendorCredentialsReader.sessionIsUsable(session) else {
            throw VendorCredentialsReader.quotaSessionExpired(
                provider: provider, session: session, vendorAction: vendorAction
            )
        }
    }

    public static func usableSession(
        _ session: OAuthSession,
        provider: String,
        vendorAction: String,
        reauthenticate: () async throws -> OAuthSession
    ) async throws -> OAuthSession {
        guard VendorCredentialsReader.sessionIsUsable(session) == false else {
            return session
        }

        do {
            let newSession = try await reauthenticate()
            try Self.requireUsableSession(newSession, provider: provider, vendorAction: vendorAction)
            return newSession
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch {
            throw VendorCredentialsReader.quotaSessionExpired(
                provider: provider,
                session: session,
                vendorAction: vendorAction
            )
        }
    }

    public static func fetchWithAuthRecovery(
        provider: String,
        session: OAuthSession,
        vendorAction: String,
        policy: QuotaAuthPolicy,
        reauthenticate: (() async throws -> OAuthSession)? = nil,
        fetch: (OAuthSession) async throws -> SubscriptionQuotaReport
    ) async throws -> SubscriptionQuotaReport {
        do {
            return try await fetch(session)
        }
        catch {
            if Self.isQuotaAuthError(error, policy: policy), let reauthenticate {
                let newSession = try await reauthenticate()
                do {
                    return try await fetch(newSession)
                }
                catch let retryError {
                    if Self.isQuotaAuthError(retryError, policy: policy) {
                        throw VendorCredentialsReader.quotaSessionExpired(
                            provider: provider, session: newSession, vendorAction: vendorAction
                        )
                    }
                    throw retryError
                }
            }
            if Self.isQuotaAuthError(error, policy: policy) {
                throw VendorCredentialsReader.quotaSessionExpired(
                    provider: provider, session: session, vendorAction: vendorAction
                )
            }
            throw error
        }
    }

    public static func fetchSubscriptionQuota(
        providerID: ProviderID,
        interactive: Bool,
        loadSession: () throws -> OAuthSession,
        fetchUsage: @escaping (OAuthSession) async throws -> SubscriptionQuotaReport
    ) async throws -> SubscriptionQuotaReport {
        let provider = providerID.quotaDisplayName
        let vendorAction = providerID.quotaReloginAction
        let session = try loadSession()
        try Self.requireUsableSession(session, provider: provider, vendorAction: vendorAction)
        let reauth: () async throws -> OAuthSession = {
            return try await VendorCredentialImporter.reimportAfterAuthFailure(provider: providerID, interactive: interactive)
        }
        return try await Self.fetchWithAuthRecovery(
            provider: provider,
            session: session,
            vendorAction: vendorAction,
            policy: providerID.quotaAuthPolicy,
            reauthenticate: reauth,
            fetch: fetchUsage
        )
    }

    public static func parseQuotaResponse<T: Decodable>(
        data: Data,
        statusCode: Int,
        operation: String,
        mapHTTPError: ((Int, String) -> TokenTorchError)? = nil
    ) throws -> T {
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200 ..< 300).contains(statusCode) else {
            if let mapHTTPError {
                throw mapHTTPError(statusCode, text)
            }
            throw TokenTorchError.message("\(operation) failed (\(statusCode)): \(Redaction.redactSecrets(text))")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        }
        catch {
            throw TokenTorchError.message(
                "Invalid \(operation) response: \(Redaction.redactSecrets(text))"
            )
        }
    }

    public static func parseQuotaResponse<T: Decodable>(
        data: Data,
        statusCode: Int,
        operation: String
    ) throws -> T {
        return try Self.parseQuotaResponse(data: data, statusCode: statusCode, operation: operation, mapHTTPError: nil)
    }
}

public struct HTTPClient: Sendable {
    /// Observes the status code, headers, and raw body of every response received within the bound task tree.
    /// Only `UsageResponseCapture` binds it, so regular fetches pay one nil check.
    @TaskLocal public static var responseRecorder: (@Sendable (URL, Int, [String: String], Data) -> Void)?

    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    private static func validatingHTTPResponse(_ response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else {
            throw TokenTorchError.message("Invalid HTTP response")
        }
        return http
    }

    public func getJSON<T: Decodable>(url: URL, headers: [String: String] = [:], timeout: TimeInterval? = nil) async throws -> T {
        let (data, http) = try await self.data(for: url, method: "GET", headers: headers, timeout: timeout)
        return try QuotaHTTP.parseQuotaResponse(data: data, statusCode: http.statusCode, operation: "GET \(url.absoluteString)")
    }

    public func data(
        for url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        if let timeout {
            request.timeoutInterval = timeout
        }
        request.httpMethod = method
        request.httpBody = body
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await self.session.data(for: request)
        let http = try Self.validatingHTTPResponse(response)
        if let recorder = Self.responseRecorder {
            let headers = http.allHeaderFields.reduce(into: [String: String]()) { result, field in
                result["\(field.key)"] = "\(field.value)"
            }
            recorder(url, http.statusCode, headers, data)
        }
        return (data, http)
    }

    public func postJSON<T: Decodable>(
        url: URL,
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> T {
        let (data, http) = try await self.data(
            for: url,
            method: "POST",
            headers: headers,
            body: body ?? Data("{}".utf8)
        )
        return try QuotaHTTP.parseQuotaResponse(data: data, statusCode: http.statusCode, operation: "POST \(url.path)")
    }

    public func paginateCursor<T: Decodable>(
        baseURL: URL,
        limit: Int,
        cursorParam: String,
        headers: [String: String] = [:],
        onPage: (T, Int) -> (hasMore: Bool, nextCursor: String?),
        pageCallback: ((Int) -> Void)? = nil
    ) async throws {
        var cursor: String?
        var pageNumber = 0
        let client = self
        while true == true {
            pageNumber += 1
            pageCallback?(pageNumber)
            guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { break }
            var items = [URLQueryItem(name: "limit", value: String(limit))]
            if let cursor { items.append(URLQueryItem(name: cursorParam, value: cursor)) }
            components.queryItems = items
            guard let url = components.url else { break }
            let page: T = try await client.getJSON(url: url, headers: headers)
            let (hasMore, next) = onPage(page, pageNumber)
            if hasMore == false || next == nil { break }
            cursor = next
        }
    }

    public func paginateNextToken<T: Decodable>(
        urlBuilder: (String?) -> URL,
        headers: [String: String] = [:],
        onPage: (T, Int) -> (hasMore: Bool, nextToken: String?),
        pageCallback: ((Int) -> Void)? = nil
    ) async throws {
        var nextPage: String?
        var pageNumber = 0
        let client = self
        while true == true {
            pageNumber += 1
            pageCallback?(pageNumber)
            let page: T = try await client.getJSON(url: urlBuilder(nextPage), headers: headers)
            let (hasMore, next) = onPage(page, pageNumber)
            if hasMore == false || next == nil { break }
            nextPage = next
        }
    }
}
