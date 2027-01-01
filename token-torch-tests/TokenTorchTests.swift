import Darwin
import Foundation
import Testing

@testable import Token_Torch

@Test func appVersionMatchesRootVersionFile() throws {
    var url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    var versionURL: URL?
    while url.path != "/" {
        let candidate = url.appendingPathComponent("VERSION")
        if FileManager.default.fileExists(atPath: candidate.path) {
            versionURL = candidate
            break
        }
        url = url.deletingLastPathComponent()
    }
    let resolved = try #require(versionURL)
    let version = try String(contentsOf: resolved, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)

    #expect(AppVersion.current == version)
}

@Test func inclusiveEndToRFC3339() throws {
    let value = try DateRange.inclusiveEndToRFC3339(end: "2026-05-31")
    #expect(value == "2026-06-01T00:00:00Z")
}

@Test func startToRFC3339() throws {
    let value = try DateRange.startToRFC3339(start: "2026-05-01")
    #expect(value == "2026-05-01T00:00:00Z")
}

@Test func parseDateRangeMonthIsNotOffByOne() throws {
    // Month boundaries must be computed in UTC, not the local time zone, otherwise a
    // positive-offset machine shifts both ends back a day (e.g. 2026-05-31 -> 2026-06-29).
    let (start, end) = try DateRange.parseDateRange(startInput: "2026-06", endInput: nil)
    #expect(start == "2026-06-01")
    #expect(end == "2026-06-30")
}

@Test func rfc3339DatePart() {
    #expect(DateRange.rfc3339DatePart("2026-05-01T12:00:00Z") == "2026-05-01")
}

@Test func redactBearerToken() {
    let input = "Auth failed: Bearer sk-admin-abc123xyz done"
    let redacted = Redaction.redactSecrets(input)
    #expect(redacted.contains("Bearer [REDACTED]"))
    #expect(!redacted.contains("sk-admin-abc123xyz"))
}

@Test func mapClaudeUsage() {
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 25, resetsAt: "2026-01-28T15:00:00Z"),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 40, resetsAt: "2026-02-01T00:00:00Z"),
        sevenDayOpus: nil,
        sevenDayOmelette: nil,
        extraUsage: nil
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "pro")
    #expect(report.windows.count == 2)
    #expect(report.planTier == "Pro")
    #expect(report.planPrice == "$20/mo")
}

@Test func mapClaudeUsageSurfacesExtraWindowsAndCredits() {
    func window() -> ClaudeQuotaProvider.ClaudeUsageWindow {
        ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 10, resetsAt: "2026-02-01T00:00:00Z")
    }
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: window(),
        sevenDay: window(),
        sevenDaySonnet: window(),
        sevenDayCowork: window(),
        extraUsage: ClaudeQuotaProvider.ClaudeExtraUsage(
            isEnabled: true,
            usedCredits: 327,
            monthlyLimit: 5000,
            utilization: 6.54,
            currency: "EUR"
        )
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "pro")
    #expect(report.windows.contains { $0.label == "7-day Sonnet window" })
    #expect(report.windows.contains { $0.label == "7-day Cowork window" })
    #expect(report.credits?.usedCents == 327)
    #expect(report.credits?.limitCents == 5000)
    #expect(report.credits?.currency == "EUR")
    #expect(report.credits?.utilizationPercent == 6.54)
}

@Test func mapClaudeUsageAddsFableWindowBelowSevenDay() {
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 2, resetsAt: "2026-09-01T19:59:59.764939+00:00"),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 10, resetsAt: "2026-09-04T08:59:59.764963+00:00"),
        limits: [
            // `session` and `weekly_all` restate five_hour / seven_day and must not add rows.
            ClaudeQuotaProvider.ClaudeLimitEntry(kind: "session", percent: 2, resetsAt: "2026-09-01T19:59:59.764939+00:00"),
            ClaudeQuotaProvider.ClaudeLimitEntry(kind: "weekly_all", percent: 10, resetsAt: "2026-09-04T08:59:59.764963+00:00"),
            ClaudeQuotaProvider.ClaudeLimitEntry(
                kind: "weekly_scoped",
                percent: 0,
                resetsAt: nil,
                scope: ClaudeQuotaProvider.ClaudeLimitScope(model: ClaudeQuotaProvider.ClaudeLimitModel(displayName: "Fable"))
            )
        ]
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    #expect(report.windows.map { $0.label } == ["5-hour window", "7-day window", QuotaWindowLabel.claudeFableShare])
}

@Test func mapClaudeUsageMapsActiveFablePercentAndReset() {
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 2, resetsAt: nil),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 10, resetsAt: nil),
        limits: [
            ClaudeQuotaProvider.ClaudeLimitEntry(
                kind: "weekly_scoped",
                percent: 37,
                resetsAt: "2026-09-04T08:59:59.764963+00:00",
                scope: ClaudeQuotaProvider.ClaudeLimitScope(model: ClaudeQuotaProvider.ClaudeLimitModel(displayName: "Fable"))
            )
        ]
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    let fable = report.windows.first { $0.label == QuotaWindowLabel.claudeFableShare }
    #expect(fable?.usedPercent == 37)
    #expect(fable?.resetsAt != nil)
}

@Test func mapClaudeUsageMatchesVersionedFableDisplayName() {
    // The display name is matched as a substring so a future "Fable 5" does not silently drop the row.
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 2, resetsAt: nil),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 10, resetsAt: nil),
        limits: [
            ClaudeQuotaProvider.ClaudeLimitEntry(
                kind: "weekly_scoped",
                percent: 12,
                resetsAt: "2026-09-04T08:59:59.764963+00:00",
                scope: ClaudeQuotaProvider.ClaudeLimitScope(model: ClaudeQuotaProvider.ClaudeLimitModel(displayName: "Fable 5"))
            )
        ]
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    #expect(report.windows.first { $0.label == QuotaWindowLabel.claudeFableShare }?.usedPercent == 12)
}

@Test func mapClaudeUsageIgnoresOtherScopedModels() {
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 2, resetsAt: nil),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 10, resetsAt: nil),
        limits: [
            ClaudeQuotaProvider.ClaudeLimitEntry(
                kind: "weekly_scoped",
                percent: 55,
                resetsAt: "2026-09-04T08:59:59.764963+00:00",
                scope: ClaudeQuotaProvider.ClaudeLimitScope(model: ClaudeQuotaProvider.ClaudeLimitModel(displayName: "Sonnet"))
            )
        ]
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    #expect(report.windows.map { $0.label } == ["5-hour window", "7-day window"])
}

@Test func decodeClaudeUsageLivePayloadSurfacesFableWindow() throws {
    // Captured verbatim from a live GET /api/oauth/usage response; locks the real wire format.
    let json = """
        {
          "extra_usage": {
            "credits_ever_enabled": true,
            "currency": null,
            "disabled_reason": null,
            "is_enabled": false,
            "monthly_limit": null,
            "used_credits": null,
            "utilization": null
          },
          "five_hour": {
            "resets_at": "2026-09-01T19:59:59.764939+00:00",
            "utilization": 2.0
          },
          "limits": [
            {
              "group": "session",
              "is_active": false,
              "kind": "session",
              "percent": 2,
              "resets_at": "2026-09-01T19:59:59.764939+00:00",
              "scope": null,
              "severity": "normal"
            },
            {
              "group": "weekly",
              "is_active": true,
              "kind": "weekly_all",
              "percent": 10,
              "resets_at": "2026-09-04T08:59:59.764963+00:00",
              "scope": null,
              "severity": "normal"
            },
            {
              "group": "weekly",
              "is_active": false,
              "kind": "weekly_scoped",
              "percent": 0,
              "resets_at": null,
              "scope": {
                "model": { "display_name": "Fable", "id": null },
                "surface": null
              },
              "severity": "normal"
            }
          ],
          "seven_day": {
            "resets_at": "2026-09-04T08:59:59.764963+00:00",
            "utilization": 10.0
          },
          "seven_day_opus": null,
          "seven_day_sonnet": null
        }
        """
    let data = Data(json.utf8)
    let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: data)
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    #expect(report.windows.map { $0.label } == ["5-hour window", "7-day window", QuotaWindowLabel.claudeFableShare])
    let fable = report.windows.first { $0.label == QuotaWindowLabel.claudeFableShare }
    #expect(fable?.usedPercent == 0)
    #expect(fable?.resetsAt == nil)
}

@Test func parseClaudeSecurityCLICredentialJSON() throws {
    let json = """
        {
          "claudeAiOauth": {
            "accessToken": "access-token",
            "refreshToken": "refresh-token",
            "expiresAt": 1778993947349,
            "rateLimitTier": "default_claude_ai",
            "subscriptionType": "pro"
          }
        }
        """

    let session = try ClaudeCredentialRepair.parseClaudeCredentialJSON(json, service: "Claude Code-credentials")

    #expect(session.accessToken == "access-token")
    #expect(session.refreshToken == "refresh-token")
    #expect(session.expiresAt == 1_778_993_947_349)
    #expect(session.rateLimitTier == "default_claude_ai")
    #expect(session.subscriptionType == "pro")
    #expect(session.source == .claudeKeychain(service: "Claude Code-credentials"))
}

@Test func securityCLIArgumentsKeepServiceAndAccountSeparate() {
    #expect(
        SecurityCLIReader.arguments(service: "Claude Code-credentials", account: "test-user")
            == ["find-generic-password", "-s", "Claude Code-credentials", "-a", "test-user", "-w"]
    )
    #expect(
        SecurityCLIReader.arguments(service: "Codex Auth", account: nil)
            == ["find-generic-password", "-s", "Codex Auth", "-w"]
    )
}

@Test func securityCLIPasswordTrimsOutputAndMapsMissingItem() throws {
    let success = ProcessRunner.Result(
        standardOutput: Data("  secret-value\n".utf8),
        standardError: Data(),
        terminationStatus: 0
    )
    let missing = ProcessRunner.Result(
        standardOutput: Data(),
        standardError: Data("not found".utf8),
        terminationStatus: 44
    )

    #expect(try SecurityCLIReader.password(from: success, service: "test") == "secret-value")
    #expect(try SecurityCLIReader.password(from: missing, service: "test") == nil)
}

@Test func securityCLIEmptyPasswordMapsToNil() throws {
    let result = ProcessRunner.Result(
        standardOutput: Data(" \n".utf8),
        standardError: Data(),
        terminationStatus: 0
    )

    #expect(try SecurityCLIReader.password(from: result, service: "test") == nil)
}

@Test func securityCLITimeoutAllowsInteractiveAuthorization() {
    #expect(SecurityCLIReader.timeout(interactive: false) == 1.5)
    #expect(SecurityCLIReader.timeout(interactive: true) == 30)
}

@Test func processRunnerCapturesConcurrentOutput() async throws {
    let result = try await ProcessRunner.run(
        executablePath: "/bin/sh",
        arguments: [
            "-c",
            "i=0; while [ $i -lt 2000 ]; do printf 1234567890; printf abcdefghij >&2; i=$((i+1)); done"
        ],
        timeout: 5
    )

    #expect(result.terminationStatus == 0)
    #expect(result.standardOutput.count == 20_000)
    #expect(result.standardError.count == 20_000)
}

@Test(arguments: Array(0 ..< 20))
func processRunnerDrainsFastExitOutput(iteration: Int) async throws {
    let expected = "fast-output-\(iteration)"
    let result = try await ProcessRunner.run(
        executablePath: "/usr/bin/printf",
        arguments: [expected],
        timeout: 1
    )

    #expect(String(data: result.standardOutput, encoding: .utf8) == expected)
}

@Test func processRunnerTimesOut() async {
    do {
        _ = try await ProcessRunner.run(
            executablePath: "/bin/sleep",
            arguments: ["2"],
            timeout: 0.05
        )
        Issue.record("Expected the process to time out.")
    }
    catch let error as ProcessRunner.Failure {
        guard case .timedOut(let commandName) = error else {
            Issue.record("Expected a timeout failure.")
            return
        }
        #expect(commandName == "sleep")
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func processRunnerPropagatesCancellation() async {
    let task = Task {
        return try await ProcessRunner.run(
            executablePath: "/bin/sleep",
            arguments: ["2"],
            timeout: 5
        )
    }
    try? await Task.sleep(nanoseconds: 50_000_000)
    task.cancel()

    do {
        _ = try await task.value
        Issue.record("Expected process cancellation.")
    }
    catch is CancellationError {
        return
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func processRunnerTimeoutKillsDescendants() async throws {
    let pidURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("token-torch-process-runner-\(UUID().uuidString).pid")
    defer { try? FileManager.default.removeItem(at: pidURL) }

    do {
        _ = try await ProcessRunner.run(
            executablePath: "/bin/sh",
            arguments: ["-c", "/bin/sleep 5 & echo $! > \"$PID_FILE\"; wait"],
            timeout: 0.2,
            environment: ["PID_FILE": pidURL.path]
        )
        Issue.record("Expected the process group to time out.")
    }
    catch let error as ProcessRunner.Failure {
        guard case .timedOut = error else {
            Issue.record("Expected a timeout failure.")
            return
        }
    }
    catch {
        Issue.record("Unexpected error: \(error)")
        return
    }

    let pidText = try String(contentsOf: pidURL, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let childPID = try #require(pid_t(pidText))
    try await Task.sleep(nanoseconds: 300_000_000)
    errno = 0
    let probe = Darwin.kill(childPID, 0)
    #expect(probe == -1)
    #expect(errno == ESRCH)
}

@Test func securityCLIReadAllPropagatesPreexistingCancellation() async {
    let task = Task {
        return try await SecurityCLIReader.readAllGenericPasswords(service: "Token Torch cancellation test")
    }
    task.cancel()

    do {
        _ = try await task.value
        Issue.record("Expected Keychain read cancellation.")
    }
    catch is CancellationError {
        return
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func claudeAccessTokenFingerprintDoesNotExposeToken() {
    let session = OAuthSession(
        accessToken: "secret-access-token",
        refreshToken: "secret-refresh-token",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: "Claude Code-credentials")
    )

    let fingerprint = ClaudeCredentialRepair.accessTokenFingerprint(session)

    #expect(fingerprint != nil)
    #expect(fingerprint != "secret-access-token")
    #expect(fingerprint?.count == 64)
}

@Test func displayPriceOptionsAppliesVATDeduction() {
    let gross = DisplayPriceOptions(currency: .eur, vatRatePercent: 19, automaticallyDeductVAT: false)
    #expect(gross.amountForDisplay(grossAmount: 119) == 119)
    #expect(gross.formatConverted(amount: 119, from: "EUR") == "€119.00")

    let net = DisplayPriceOptions(currency: .eur, vatRatePercent: 19, automaticallyDeductVAT: true)
    #expect(abs(net.amountForDisplay(grossAmount: 119) - 100) < 0.001)
    #expect(net.formatConverted(amount: 119, from: "EUR") == "€100.00")
}

@Test func displayPriceOptionsNeverDeductsVATFromUSDAmounts() {
    #expect(DisplayCurrency.usd.allowsVATDeduction == false)
    #expect(DisplayCurrency.eur.allowsVATDeduction == true)
    let usd = DisplayPriceOptions(currency: .usd, vatRatePercent: 19, automaticallyDeductVAT: true)
    #expect(usd.amountForDisplay(grossAmount: 119) == 119)
    #expect(usd.formatConverted(amount: 119, from: "USD") == "$119.00")
    #expect(usd.formatMinorUnits(11_900, from: "USD") == "$119.00")
}

@Test func displayPriceOptionsNormalizesVATRate() {
    #expect(DisplayPriceOptions.normalizeVATRate(-5) == 0)
    #expect(DisplayPriceOptions.normalizeVATRate(150) == 100)
    #expect(DisplayPriceOptions.normalizeVATRate(19.5) == 19.5)
}

@Test func displayPriceOptionsNeverDeductsVATFromUSDListPrices() {
    let net = DisplayPriceOptions(currency: .usd, vatRatePercent: 19, automaticallyDeductVAT: true)
    #expect(net.formatPlanPrice("$200/mo", eurGross: 214.20) == "$200.00/mo")
    let gross = DisplayPriceOptions(currency: .usd, vatRatePercent: 19, automaticallyDeductVAT: false)
    #expect(gross.formatPlanPrice("$20/mo", eurGross: nil) == "$20.00/mo")
}

@Test func displayPriceOptionsUsesVendorEuroPlanPrice() {
    let gross = DisplayPriceOptions(currency: .eur, vatRatePercent: 19, automaticallyDeductVAT: false)
    #expect(gross.formatPlanPrice("$200/mo", eurGross: 214.20) == "€214.20/mo")
    let net = DisplayPriceOptions(currency: .eur, vatRatePercent: 19, automaticallyDeductVAT: true)
    #expect(net.formatPlanPrice("$200/mo", eurGross: 214.20) == "€180.00/mo")
    // No vendor euro price (Copilot, Cursor): the net USD list price is converted and never VAT-deducted.
    #expect(net.formatPlanPrice("$10/mo", eurGross: nil) == "€\(String(format: "%.2f", 10 * Pricing.usdToEUR))/mo")
}

@Test func providerPreferencesDecodesLegacyWithoutVATSettings() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":20}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.vatRatePercent == 0)
    #expect(!prefs.automaticallyDeductVAT)
}

@Test func vendorCredentialImportSourceStoreRoundTripsSourceMetadata() throws {
    let defaults = try TemporaryUserDefaults.make()

    let source = CredentialSource.claudeKeychain(service: "Claude Code-credentials-test")
    VendorCredentialImportSourceStore.save(source, provider: .claude, defaults: defaults)
    #expect(VendorCredentialImportSourceStore.load(provider: .claude, defaults: defaults) == source)

    VendorCredentialImportSourceStore.delete(provider: .claude, defaults: defaults)
    #expect(VendorCredentialImportSourceStore.load(provider: .claude, defaults: defaults) == nil)
}

@Test func vendorCredentialImportSourceStoreDeleteAllRemovesEveryProvider() throws {
    let defaults = try TemporaryUserDefaults.make()

    VendorCredentialImportSourceStore.save(.claudeKeychain(service: "claude"), provider: .claude, defaults: defaults)
    VendorCredentialImportSourceStore.save(.codexKeychain, provider: .codex, defaults: defaults)
    VendorCredentialImportSourceStore.save(.cursorSqlite, provider: .cursor, defaults: defaults)

    VendorCredentialImportSourceStore.deleteAll(defaults: defaults)

    #expect(VendorCredentialImportSourceStore.load(provider: .claude, defaults: defaults) == nil)
    #expect(VendorCredentialImportSourceStore.load(provider: .codex, defaults: defaults) == nil)
    #expect(VendorCredentialImportSourceStore.load(provider: .cursor, defaults: defaults) == nil)
}

@Test func currencyConverterConvertsBetweenUsdAndEur() {
    let toEUR = CurrencyConverter.convert(amount: 100, from: "USD", to: .eur)
    #expect(toEUR.code == "EUR")
    #expect(abs(toEUR.amount - 100 * Pricing.usdToEUR) < 0.0001)

    let toUSD = CurrencyConverter.convert(amount: 100, from: "EUR", to: .usd)
    #expect(toUSD.code == "USD")
    #expect(abs(toUSD.amount - 100 / Pricing.usdToEUR) < 0.0001)

    let identity = CurrencyConverter.convert(amount: 42, from: "usd", to: .usd)
    #expect(identity.amount == 42)
    #expect(identity.code == "USD")
}

@Test func currencyConverterPassesThroughUnsupportedSource() {
    let result = CurrencyConverter.convert(amount: 100, from: "GBP", to: .eur)
    #expect(result.amount == 100)
    #expect(result.code == "GBP")
}

@Test func currencyConverterFormatsSymbolsAndCodeFallback() {
    #expect(CurrencyConverter.format(amount: 3.27, code: "EUR") == "€3.27")
    #expect(CurrencyConverter.format(amount: 3.27, code: "USD") == "$3.27")
    #expect(CurrencyConverter.format(amount: 3.27, code: "GBP") == "GBP 3.27")
}

@Test func providerPreferencesDecodesLegacyWithoutDisplayCurrency() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":20}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.refreshIntervalMinutes == 20)
    #expect(prefs.displayCurrency == DisplayCurrency.systemDefault)
    #expect(prefs.menuBarIcon == .cursor)
    #expect(!prefs.showCursorUsageValueAndBonus)
}

@Test func providerPreferencesCursorValueRowsSettingRoundTripsThroughCoding() throws {
    var prefs = ProviderPreferences()
    prefs.showCursorUsageValueAndBonus = true
    let data = try JSONEncoder().encode(prefs)
    let decoded = try JSONDecoder().decode(ProviderPreferences.self, from: data)
    #expect(decoded.showCursorUsageValueAndBonus)
}

@Test func providerPreferencesClaudeFableSettingRoundTripsThroughCoding() throws {
    var prefs = ProviderPreferences()
    #expect(prefs.showClaudeFableUsage == false)
    prefs.showClaudeFableUsage = true
    let data = try JSONEncoder().encode(prefs)
    let decoded = try JSONDecoder().decode(ProviderPreferences.self, from: data)
    #expect(decoded.showClaudeFableUsage)
}

@Test func providerPreferencesDecodesLegacyWithoutClaudeFableSetting() throws {
    // Prefs written before the Fable opt-in must still decode, with the row hidden by default.
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":15}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.showClaudeFableUsage == false)
}

@Test func providerPreferencesDecodesLegacyWithoutClaudeRepairSettings() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":15}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(!prefs.claudeAutomaticRepair)
    #expect(prefs.claudeCLIPath == nil)
}

@Test func providerPreferencesClaudeRepairSettingsRoundTripThroughCoding() throws {
    var prefs = ProviderPreferences()
    prefs.claudeAutomaticRepair = true
    prefs.claudeCLIPath = "/opt/homebrew/bin/claude"
    let data = try JSONEncoder().encode(prefs)
    let decoded = try JSONDecoder().decode(ProviderPreferences.self, from: data)
    #expect(decoded.claudeAutomaticRepair)
    #expect(decoded.claudeCLIPath == "/opt/homebrew/bin/claude")
}

@Test func claudeAutomaticRepairFallsThroughAfterSilentImporterAuthFailure() {
    var prefs = ProviderPreferences()
    prefs.claudeAutomaticRepair = true
    let error = TokenTorchError.missingCredentials("Claude silent import unavailable")

    #expect(
        UsageOrchestrator.shouldContinueAfterImporterAuthorizationFailure(
            provider: .claude,
            preferences: prefs,
            interactive: false,
            error: error
        ))
    #expect(
        UsageOrchestrator.shouldReturnNeedsAuthorizationAfterImporterFailure(
            provider: .claude,
            preferences: prefs,
            interactive: false,
            error: error
        ) == false
    )

    #expect(
        UsageOrchestrator.shouldContinueAfterImporterAuthorizationFailure(
            provider: .codex,
            preferences: prefs,
            interactive: false,
            error: error
        ) == false
    )
    #expect(
        UsageOrchestrator.shouldReturnNeedsAuthorizationAfterImporterFailure(
            provider: .codex,
            preferences: prefs,
            interactive: false,
            error: error
        )
    )

    #expect(
        UsageOrchestrator.shouldContinueAfterImporterAuthorizationFailure(
            provider: .claude,
            preferences: prefs,
            interactive: true,
            error: error
        ) == false
    )

    prefs.claudeAutomaticRepair = false
    #expect(
        UsageOrchestrator.shouldContinueAfterImporterAuthorizationFailure(
            provider: .claude,
            preferences: prefs,
            interactive: false,
            error: error
        ) == false
    )
    #expect(
        UsageOrchestrator.shouldReturnNeedsAuthorizationAfterImporterFailure(
            provider: .claude,
            preferences: prefs,
            interactive: false,
            error: error
        )
    )
}

@Test func claudeRepairPrefersValidExplicitExecutablePath() {
    let resolved = ClaudeCredentialRepair.resolvedExecutable(
        named: "claude",
        environment: ["PATH": "/nonexistent"],
        explicitPath: "/bin/ls"
    )
    #expect(resolved == "/bin/ls")
}

@Test func claudeRepairFallsBackToPathWhenExplicitPathInvalid() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let executable = dir.appendingPathComponent("claude")
    try Data().write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

    let fallback = ClaudeCredentialRepair.resolvedExecutable(
        named: "claude",
        environment: ["PATH": dir.path],
        explicitPath: "/does/not/exist/claude"
    )
    #expect(fallback == executable.path)

    let unset = ClaudeCredentialRepair.resolvedExecutable(
        named: "claude",
        environment: ["PATH": dir.path],
        explicitPath: nil
    )
    #expect(unset == executable.path)
}

@Test func claudeRepairFindsNativeInstallOutsideLaunchdPath() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let binDirectory = home.appendingPathComponent(".local/bin")
    try FileManager.default.createDirectory(at: binDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    let executable = binDirectory.appendingPathComponent("claude")
    try Data().write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

    let resolved = ClaudeCredentialRepair.resolvedExecutable(
        named: "claude",
        environment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
        homeDirectory: home
    )
    #expect(resolved == executable.path)
}

@Test func claudeCredentialPathsMapHashedKeychainServiceToConfigDir() {
    let configDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/claude")
    let service = ClaudeCredentialPaths.keychainService(forConfigDir: configDir)
    let resolved = ClaudeCredentialPaths.configDir(forKeychainService: service)
    #expect(resolved == configDir)
    #expect(
        ClaudeCredentialPaths.configDir(for: .claudeKeychain(service: service)) == configDir
    )
}

@Test func claudeRepairSelectsConfigDirectoryFromBaselineSource() {
    let configDir = URL(fileURLWithPath: "/Users/example/.config/claude")
    let service = ClaudeCredentialPaths.keychainService(forConfigDir: configDir)
    let baseline = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: service)
    )
    let selected = ClaudeCredentialRepair.selectedRepairConfigDirEnvironmentValue(
        baseline: baseline,
        environment: ["CLAUDE_CONFIG_DIR": configDir.path, "HOME": "/Users/example"]
    )
    #expect(selected == configDir.path)
}

@Test func claudeRepairSelectsEmptyConfigDirForDefaultKeychainService() {
    let baseline = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: ClaudeCredentialPaths.defaultKeychainService)
    )
    let selected = ClaudeCredentialRepair.selectedRepairConfigDirEnvironmentValue(baseline: baseline, environment: [:])
    #expect(selected == "")
}

@Test func claudeConfigDirEnvironmentValueKeepsExplicitDefaultDirectoryForHashedService() {
    let defaultDir = ClaudeCredentialPaths.defaultConfigDir()
    let service = ClaudeCredentialPaths.keychainService(forConfigDir: defaultDir)
    #expect(service != ClaudeCredentialPaths.defaultKeychainService)
    #expect(ClaudeCredentialPaths.configDirEnvironmentValue(for: .claudeKeychain(service: service), environment: [:]) == defaultDir.path)
    #expect(ClaudeCredentialPaths.configDirEnvironmentValue(for: .codexKeychain, environment: [:]) == nil)
}

@Test func claudeRepairUsesOneShellForEmptyKeyAndUsageCommand() {
    let claudePath = "/Applications/Claude Code/claude"
    let configDir = URL(fileURLWithPath: "/Users/example/.config/claude")
    #expect(ClaudeCredentialRepair.usageRefreshShellPath == "/bin/zsh")
    #expect(
        ClaudeCredentialRepair.usageRefreshShellScript
            == #"if [[ -n "$2" ]]; then export CLAUDE_CONFIG_DIR="$2"; else unset CLAUDE_CONFIG_DIR; fi; ANTHROPIC_API_KEY="" exec "$1" -p "/usage" ${3:+--debug-file} ${3:+"$3"}"#
    )
    #expect(
        ClaudeCredentialRepair.usageRefreshShellArguments(claudePath: claudePath, configDir: configDir.path, debugLogPath: "/tmp/debug.log")
            == [
                "-c",
                ClaudeCredentialRepair.usageRefreshShellScript,
                "token-torch-claude-repair",
                claudePath,
                configDir.path,
                "/tmp/debug.log"
            ]
    )
}

@Test func claudeRepairManualCommandUnsetsConfigDirForDefaultProfile() {
    #expect(ClaudeCredentialRepair.manualRefreshCommand(configDir: "") == #"env -u CLAUDE_CONFIG_DIR ANTHROPIC_API_KEY="" claude -p "/usage""#)
    #expect(
        ClaudeCredentialRepair.manualRefreshCommand(configDir: "/Users/example/.config/claude")
            == #"CLAUDE_CONFIG_DIR="/Users/example/.config/claude" ANTHROPIC_API_KEY="" claude -p "/usage""#
    )
}

@Test func claudeRepairLogIndentsEntriesAndNeverWritesTokens() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fileURL = directory.appendingPathComponent("claude-repair.log")
    let defaults = try TemporaryUserDefaults.make()
    defaults.set(true, forKey: AppBrand.claudeRepairLogEnabledKey)
    let session = OAuthSession(
        accessToken: "sk-ant-oat01-secretaccesstokenvalue",
        refreshToken: "sk-ant-ort01-secretrefreshtokenvalue",
        expiresAt: 1_800_000_000_000,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: ClaudeCredentialPaths.defaultKeychainService)
    )
    let now = Date(timeIntervalSince1970: 1_799_999_000)

    ClaudeRepairLog.write("first\nsession: \(ClaudeRepairLog.describe(session, now: now))", attemptID: "abc12345", now: now, fileURL: fileURL, defaults: defaults)
    ClaudeRepairLog.write("second", attemptID: "abc12345", now: now, fileURL: fileURL, defaults: defaults)

    let contents = try String(contentsOf: fileURL, encoding: .utf8)
    let lines = contents.split(separator: "\n").map(String.init)
    #expect(lines.count == 3)
    #expect(lines[0] == "2027-01-15T07:43:20.000Z [abc12345] first")
    #expect(lines[1].hasPrefix("    session: Keychain \"Claude Code-credentials\", token sha256 ") == true)
    #expect(lines[1].hasSuffix(", expires 2027-01-15T08:00:00.000Z (1000s from now), usable true") == true)
    #expect(lines[2] == "2027-01-15T07:43:20.000Z [abc12345] second")
    #expect(contents.contains("secret") == false)
    let permissions = try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber
    #expect(permissions?.intValue == 0o600)
}

@Test func claudeRepairLogIsOffUntilEnabled() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fileURL = directory.appendingPathComponent("claude-repair.log")
    let defaults = try TemporaryUserDefaults.make()

    ClaudeRepairLog.write("hidden", attemptID: "abc12345", fileURL: fileURL, defaults: defaults)
    #expect(FileManager.default.fileExists(atPath: directory.path) == false)
    #expect(ClaudeRepairLog.statusLabel(defaults: defaults).contains(ClaudeRepairLog.enableCommand) == true)
    #expect(Redaction.redactSecrets(ClaudeRepairLog.enableCommand) == ClaudeRepairLog.enableCommand)

    defaults.set(true, forKey: AppBrand.claudeRepairLogEnabledKey)
    ClaudeRepairLog.write("shown", attemptID: "abc12345", fileURL: fileURL, defaults: defaults)
    #expect(try String(contentsOf: fileURL, encoding: .utf8).contains("shown") == true)
    #expect(ClaudeRepairLog.statusLabel(defaults: defaults) == ClaudeRepairLog.fileURL().path)
}

@Test func claudeRepairReportsAuthenticationEnvironmentStatesWithoutValues() {
    let states = ClaudeCredentialRepair.authenticationEnvironmentStates(
        environment: [
            "ANTHROPIC_API_KEY": "secret-value",
            "ANTHROPIC_AUTH_TOKEN": "",
            "CLAUDE_CONFIG_DIR": "/Users/example/.config/claude"
        ]
    )
    let byKey = Dictionary(uniqueKeysWithValues: states.map { ($0.key, $0.state) })
    #expect(byKey["ANTHROPIC_API_KEY"] == "nonempty")
    #expect(byKey["ANTHROPIC_AUTH_TOKEN"] == "empty")
    #expect(byKey["CLAUDE_CODE_OAUTH_TOKEN"] == "unset")
    #expect(byKey["CLAUDE_CONFIG_DIR"] == "nonempty")
}

@Test func claudeRepairShellPassesConfigDirAndEmptyAnthropicAPIKeyBeforeExec() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let configDirectory = directory.appendingPathComponent("claude-config")
    try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
    let fakeClaude = directory.appendingPathComponent("claude")
    let script = """
        #!/bin/zsh
        if [[ "${ANTHROPIC_API_KEY+x}" != "x" ]]; then
            print -r -- "ANTHROPIC_API_KEY is not set"
            exit 9
        fi
        if [[ -n "$ANTHROPIC_API_KEY" ]]; then
            print -r -- "ANTHROPIC_API_KEY is not empty"
            exit 10
        fi
        if [[ "$CLAUDE_CONFIG_DIR" != "\(configDirectory.path)" ]]; then
            print -r -- "CLAUDE_CONFIG_DIR mismatch:$CLAUDE_CONFIG_DIR"
            exit 11
        fi
        print -r -- "$*|$UNRELATED|$CLAUDE_CONFIG_DIR"
        """
    try script.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeClaude.path)
    let environment = [
        "ANTHROPIC_API_KEY": "must-not-reach-claude",
        "UNRELATED": "preserved",
        "CLAUDE_CONFIG_DIR": "/wrong/profile"
    ]

    let result = try await ProcessRunner.runInPseudoTerminal(
        executablePath: ClaudeCredentialRepair.usageRefreshShellPath,
        arguments: ClaudeCredentialRepair.usageRefreshShellArguments(
            claudePath: fakeClaude.path,
            configDir: configDirectory.path,
            debugLogPath: "/tmp/debug.log"
        ),
        timeout: 5,
        environment: environment
    )
    let output = try #require(String(data: result.standardOutput, encoding: .utf8))
        .trimmingCharacters(in: .whitespacesAndNewlines)

    #expect(result.terminationStatus == 0)
    #expect(output == "-p /usage --debug-file /tmp/debug.log|preserved|\(configDirectory.path)")
}

@Test func claudeRepairShellUnsetsConfigDirForDefaultProfile() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fakeClaude = directory.appendingPathComponent("claude")
    let script = """
        #!/bin/zsh
        print -r -- "[${CLAUDE_CONFIG_DIR-unset}]"
        """
    try script.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeClaude.path)

    let result = try await ProcessRunner.runInPseudoTerminal(
        executablePath: ClaudeCredentialRepair.usageRefreshShellPath,
        arguments: ClaudeCredentialRepair.usageRefreshShellArguments(claudePath: fakeClaude.path, configDir: "", debugLogPath: "/tmp/debug.log"),
        timeout: 5,
        environment: ["CLAUDE_CONFIG_DIR": "/wrong/profile"]
    )
    let output = try #require(String(data: result.standardOutput, encoding: .utf8))
        .trimmingCharacters(in: .whitespacesAndNewlines)

    #expect(result.terminationStatus == 0)
    #expect(output == "[unset]")
}

@Test func claudeRepairShellOmitsDebugFileWithoutPath() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fakeClaude = directory.appendingPathComponent("claude")
    let script = """
        #!/bin/zsh
        print -r -- "$#|$*"
        """
    try script.write(to: fakeClaude, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeClaude.path)

    let result = try await ProcessRunner.runInPseudoTerminal(
        executablePath: ClaudeCredentialRepair.usageRefreshShellPath,
        arguments: ClaudeCredentialRepair.usageRefreshShellArguments(claudePath: fakeClaude.path, configDir: "", debugLogPath: ""),
        timeout: 5,
        environment: [:]
    )
    let output = try #require(String(data: result.standardOutput, encoding: .utf8))
        .trimmingCharacters(in: .whitespacesAndNewlines)

    #expect(result.terminationStatus == 0)
    #expect(output == "2|-p /usage")
}

@Test func processRunnerPseudoTerminalExposesControllingTerminal() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let sourceURL = directory.appendingPathComponent("controlling_terminal_probe.c")
    let probeURL = directory.appendingPathComponent("controlling_terminal_probe")
    let source = """
        #include <fcntl.h>
        #include <stdio.h>
        #include <unistd.h>

        int main(void) {
            if (!isatty(0) || !isatty(1) || !isatty(2)) {
                puts("tty-missing");
                return 11;
            }
            int tty = open("/dev/tty", O_RDWR);
            if (tty < 0) {
                puts("no-dev-tty");
                return 12;
            }
            close(tty);
            pid_t pid = getpid();
            pid_t sid = getsid(0);
            if (sid != pid) {
                printf("not-session-leader:%d:%d\\n", (int)pid, (int)sid);
                return 13;
            }
            pid_t pgid = getpgrp();
            pid_t tpgid = tcgetpgrp(0);
            if (tpgid != pgid) {
                printf("not-foreground:%d:%d\\n", (int)pgid, (int)tpgid);
                return 14;
            }
            puts("controlling-ok");
            return 0;
        }
        """
    try source.write(to: sourceURL, atomically: true, encoding: .utf8)
    let compile = try await ProcessRunner.run(
        executablePath: "/usr/bin/cc",
        arguments: ["-o", probeURL.path, sourceURL.path],
        timeout: 10
    )
    #expect(compile.terminationStatus == 0)

    let result = try await ProcessRunner.runInPseudoTerminal(
        executablePath: probeURL.path,
        arguments: [],
        timeout: 5
    )
    let output = try #require(String(data: result.standardOutput, encoding: .utf8))
        .trimmingCharacters(in: .whitespacesAndNewlines)

    #expect(result.terminationStatus == 0)
    #expect(result.standardError.isEmpty)
    #expect(output == "controlling-ok")
}

@Test func processRunnerPseudoTerminalMergesStandardStreams() async throws {
    let result = try await ProcessRunner.runInPseudoTerminal(
        executablePath: "/bin/zsh",
        arguments: [
            "-c",
            #"print -r -- "out-line"; print -r -- "err-line" >&2"#
        ],
        timeout: 2
    )
    let output = try #require(String(data: result.standardOutput, encoding: .utf8))

    #expect(result.terminationStatus == 0)
    #expect(result.standardError.isEmpty)
    #expect(output.contains("out-line"))
    #expect(output.contains("err-line"))
}

@Test func processRunnerPseudoTerminalTimesOut() async {
    do {
        _ = try await ProcessRunner.runInPseudoTerminal(
            executablePath: "/bin/sleep",
            arguments: ["2"],
            timeout: 0.05
        )
        Issue.record("Expected the pseudo-terminal process to time out.")
    }
    catch let error as ProcessRunner.Failure {
        guard case .timedOut(let commandName) = error else {
            Issue.record("Expected a timeout failure.")
            return
        }
        #expect(commandName == "sleep")
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func claudeRepairFailureUsesMergedPseudoTerminalOutput() {
    let result = ProcessRunner.Result(
        standardOutput: Data("refresh failed on pty".utf8),
        standardError: Data(),
        terminationStatus: 1
    )

    do {
        _ = try ClaudeCredentialRepair.validateUsageRefreshResult(
            result,
            executablePath: "/usr/local/bin/claude"
        )
        Issue.record("Expected Claude repair failure")
    }
    catch TokenTorchError.claudeRepairFailed(let message, let commandOutput) {
        #expect(message == "refresh failed on pty")
        #expect(commandOutput == "refresh failed on pty")
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func claudeRepairCapturesUsageCommandOutput() throws {
    let result = ProcessRunner.Result(
        standardOutput: Data("Claude usage refresh output".utf8),
        standardError: Data(),
        terminationStatus: 0
    )

    let output = try ClaudeCredentialRepair.validateUsageRefreshResult(
        result,
        executablePath: "/usr/local/bin/claude"
    )
    #expect(output == "Claude usage refresh output")
}

@Test func claudeRepairFailureCarriesCommandOutput() {
    let result = ProcessRunner.Result(
        standardOutput: Data("Claude usage refresh output".utf8),
        standardError: Data("refresh failed".utf8),
        terminationStatus: 1
    )

    do {
        _ = try ClaudeCredentialRepair.validateUsageRefreshResult(
            result,
            executablePath: "/usr/local/bin/claude"
        )
        Issue.record("Expected Claude repair failure")
    }
    catch TokenTorchError.claudeRepairFailed(let message, let commandOutput) {
        #expect(message == "refresh failed")
        #expect(commandOutput == "Claude usage refresh output\n\nstderr:\nrefresh failed")
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func providerPreferencesNotifyOnRepairFailureDefaultsTrue() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":15}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.notifyOnRepairFailure)
}

@Test func providerPreferencesNotifyOnRepairFailureRoundTripThroughCoding() throws {
    var prefs = ProviderPreferences()
    prefs.notifyOnRepairFailure = false
    let data = try JSONEncoder().encode(prefs)
    let decoded = try JSONDecoder().decode(ProviderPreferences.self, from: data)
    #expect(!decoded.notifyOnRepairFailure)
}

@Test func allProvidersResultClaudeRepairFailureMessage() {
    let repairResult = AllProvidersResult(results: [
        ProviderFetchResult(
            provider: .claude,
            reports: [
                .error(
                    provider: .claude,
                    mode: "subscription",
                    message: "repair failed",
                    diagnosticOutput: "command output",
                    isRepairFailure: true
                )
            ])
    ])
    #expect(repairResult.claudeRepairFailureMessage == "repair failed")

    let plainError = AllProvidersResult(results: [
        ProviderFetchResult(
            provider: .claude,
            reports: [
                .error(
                    provider: .claude,
                    mode: "subscription",
                    message: "other error",
                    diagnosticOutput: nil,
                    isRepairFailure: false
                )
            ])
    ])
    #expect(plainError.claudeRepairFailureMessage == nil)
}

@Test func errorRowTextIncludesClaudeCommandOutput() {
    let text = UsageMenuItemViews.errorRowText(
        mode: "subscription",
        message: "repair failed",
        diagnosticOutput: "usage details"
    )

    #expect(text == "subscription: repair failed\n\nclaude -p \"/usage\" output:\nusage details")
}

@Test func appNotificationClaudeRepairFailedCarriesMessage() {
    let notification = AppNotification.claudeRepairFailed(message: "token unchanged")
    #expect(notification.identifier == "token-torch.claude-repair-failed")
    #expect(notification.title == "Claude Code credential repair failed")
    #expect(notification.body == "token unchanged")
}

@Test func appNotificationUpdateAvailableNamesVersionAndUsesStableIdentifier() {
    let notification = AppNotification.updateAvailable(version: "5.14.0")
    #expect(notification.identifier == AppNotification.updateAvailableIdentifier)
    #expect(notification.title == "\(AppBrand.displayName) 5.14.0 is available")
    #expect(notification.playsSound)
}

@Test func sparkleRequiresSignedFeedAndVerifiedArchives() throws {
    // The tests run inside the app, so Bundle.main is the shipped Info.plist.
    let info = try #require(Bundle.main.infoDictionary)
    #expect(info["SURequireSignedFeed"] as? Bool == true)
    #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
    let feed = try #require(URL(string: info["SUFeedURL"] as? String ?? ""))
    #expect(feed.scheme == "https")
    #expect(feed.host == "heikopanjas.github.io")
    let publicKey = try #require(info["SUPublicEDKey"] as? String)
    #expect(Data(base64Encoded: publicKey)?.count == 32)
}

@Test func updatesAreDisabledInTheUnitTestHost() {
    #expect(AppEnvironment.isRunningUnitTests)
    #expect(AppEnvironment.updatesEnabled == false)
}

@Test func infoVersionLineShowsVersionAndBuild() {
    let line = InfoSettingsCopy.versionLine()
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    #expect(line == "Version \(version) (\(build))")
}

@Test func appNotificationWelcomeHasStableIdentifier() {
    #expect(AppNotification.welcome.identifier == "token-torch.welcome")
    #expect(AppNotification.welcome.title.contains(AppBrand.displayName))
    #expect(!AppNotification.welcome.playsSound)
}

@Test func menuBarIconProviderMapsPdfResources() {
    #expect(MenuBarIconProvider.topOfProviderList.pdfResourceName == nil)
    #expect(MenuBarIconProvider.anthropic.pdfResourceName == "anthropic")
    #expect(MenuBarIconProvider.claudeCode.pdfResourceName == "claude")
    #expect(MenuBarIconProvider.codex.pdfResourceName == "codex")
    #expect(MenuBarIconProvider.openai.pdfResourceName == "openai")
    #expect(MenuBarIconProvider.cursor.pdfResourceName == "cursor")
    #expect(MenuBarIconProvider.copilot.pdfResourceName == "githubcopilot")
}

@Test func topProviderSectionUsesFirstEnabledRowInOrder() {
    var prefs = ProviderPreferences()
    prefs.setSectionOrder([
        ProviderSection(provider: .copilot, kind: .subscription),
        ProviderSection(provider: .claude, kind: .subscription)
    ])
    prefs.setSection(ProviderSection(provider: .copilot, kind: .subscription), enabled: true)
    #expect(prefs.topProviderSection == ProviderSection(provider: .copilot, kind: .subscription))
    prefs.setSection(ProviderSection(provider: .copilot, kind: .subscription), enabled: false)
    #expect(prefs.topProviderSection == ProviderSection(provider: .claude, kind: .subscription))
}

@Test func providerSectionAllSectionsCoversSixMenuViews() {
    #expect(
        ProviderSection.allSections == [
            ProviderSection(provider: .claude, kind: .subscription),
            ProviderSection(provider: .claude, kind: .orgBilling),
            ProviderSection(provider: .codex, kind: .subscription),
            ProviderSection(provider: .codex, kind: .orgBilling),
            ProviderSection(provider: .cursor, kind: .subscription),
            ProviderSection(provider: .copilot, kind: .subscription)
        ])
}

@Test func providerPreferencesDecodesLegacyWithoutSectionOrder() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":15}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.sectionOrder == ProviderSection.allSections)
    #expect(prefs.orderedSections() == ProviderSection.allSections)
}

@Test func orderedSectionsDropsUnknownAndAppendsMissing() {
    var prefs = ProviderPreferences()
    let cursorSub = ProviderSection(provider: .cursor, kind: .subscription)
    let codexOrg = ProviderSection(provider: .codex, kind: .orgBilling)
    // Stored order omits three valid sections; they should be appended in allSections order.
    prefs.setSectionOrder([cursorSub, codexOrg])
    let expected =
        [cursorSub, codexOrg]
        + ProviderSection.allSections.filter { $0 != cursorSub && $0 != codexOrg }
    #expect(prefs.orderedSections() == expected)
    #expect(prefs.sectionOrderIndex(of: cursorSub) == 0)
    #expect(prefs.providerOrderIndex(of: .cursor) == 0)
}

@Test func sectionEnabledMapsToCorrectModeFlag() {
    var prefs = ProviderPreferences(
        claude: .init(subscriptionQuotaEnabled: false, orgBillingEnabled: false),
        codex: .init(subscriptionQuotaEnabled: false, orgBillingEnabled: false),
        cursor: .init(subscriptionQuotaEnabled: false, orgBillingEnabled: false),
        copilot: .init(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    )
    let claudeSub = ProviderSection(provider: .claude, kind: .subscription)
    let claudeOrg = ProviderSection(provider: .claude, kind: .orgBilling)

    prefs.setSection(claudeSub, enabled: true)
    #expect(prefs.isSectionEnabled(claudeSub))
    #expect(prefs.claude.subscriptionQuotaEnabled)
    // Enabling the subscription view must not flip the org-billing flag.
    #expect(!prefs.isSectionEnabled(claudeOrg))
    #expect(!prefs.claude.orgBillingEnabled)

    prefs.setSection(claudeOrg, enabled: true)
    #expect(prefs.isSectionEnabled(claudeOrg))
    #expect(prefs.claude.orgBillingEnabled)

    prefs.setSection(claudeSub, enabled: false)
    #expect(!prefs.isSectionEnabled(claudeSub))
    #expect(prefs.isSectionEnabled(claudeOrg))
}

@Test func sectionOrderRoundTripsThroughCoding() throws {
    var prefs = ProviderPreferences()
    let custom = ProviderSection.allSections.reversed().map { $0 }
    prefs.setSectionOrder(custom)
    let data = try JSONEncoder().encode(prefs)
    let decoded = try JSONDecoder().decode(ProviderPreferences.self, from: data)
    #expect(decoded.sectionOrder == custom)
    #expect(decoded.orderedSections() == custom)
}

@Test func mapCursorIndividualUsage() {
    let usage = CursorQuotaProvider.CursorUsageResponse(
        billingCycleStart: "1768399334000",
        billingCycleEnd: "1771077734000",
        planUsage: CursorQuotaProvider.CursorPlanUsage(
            includedSpend: 23_222,
            totalSpend: 57_318,
            bonusSpend: 17_318,
            remaining: 16_778,
            limit: 40_000,
            autoPercentUsed: 0,
            apiPercentUsed: 46.444,
            totalPercentUsed: 15.48
        ),
        spendLimitUsage: nil,
        displayMessage: "You've used 46% of your usage limit"
    )
    let plan = CursorQuotaProvider.CursorPlanResponse(
        planInfo: CursorQuotaProvider.CursorPlanInfo(
            planName: "Ultra",
            includedAmountCents: 40_000,
            price: "$200/mo",
            billingCycleEnd: "1771077734000"
        )
    )
    let report = CursorQuotaProvider.mapUsage(usage: usage, plan: plan, membershipType: "ultra")
    #expect(report.planTier == "Ultra")
    #expect(report.apiAllowance?.usedCents == 18_578)
    #expect(report.periodSpendCents == 23_222)
    #expect(report.totalSpendCents == 57_318)
    #expect(report.bonusSpendCents == 17_318)
}

@Test func mapCodexUsageFromSnakeCaseJSON() throws {
    let json = """
        {"plan_type":"prolite","rate_limit":{"primary_window":{"used_percent":6,"limit_window_seconds":18000,"reset_at":1738300000},"secondary_window":{"used_percent":24,"limit_window_seconds":604800,"reset_at":1738900000}},"code_review_rate_limit":null,"credits":{"has_credits":false,"balance":"0"}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    let fiveHour = try #require(report.windows.first { $0.label == "5-hour window" })
    let sevenDay = try #require(report.windows.first { $0.label == "7-day window" })
    #expect(fiveHour.usedPercent == 6)
    #expect(sevenDay.usedPercent == 24)
    #expect(report.planTier == "Pro 100")
    #expect(report.planPrice == "$100/mo")
}

@Test func mapCodexRoutesReversedWindowSlotsByDuration() throws {
    let json = """
        {"rate_limit":{
        "primary_window":{"used_percent":73,"limit_window_seconds":604800,"reset_at":1738900000},
        "secondary_window":{"used_percent":11,"limit_window_seconds":18000,"reset_at":1738300000}}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    let fiveHour = try #require(report.windows.first { $0.label == "5-hour window" })
    let sevenDay = try #require(report.windows.first { $0.label == "7-day window" })

    #expect(report.windows.map(\.label) == ["5-hour window", "7-day window"])
    #expect(fiveHour.usedPercent == 11)
    #expect(sevenDay.usedPercent == 73)
}

@Test func mapCodexRoutesWeeklyOnlyPrimaryWindowByDuration() throws {
    let json = """
        {"rate_limit":{
        "allowed":false,"limit_reached":true,
        "primary_window":{"used_percent":41,"limit_window_seconds":604800,"reset_at":1738900000},
        "secondary_window":null},
        "rate_limit_reached_type":"primary"}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)

    #expect(report.windows.count == 1)
    #expect(report.windows.first?.label == "7-day window")
    #expect(report.windows.first?.usedPercent == 41)
    #expect(report.notes.contains { $0.label == "Rate limit type" && $0.value == "weekly limit" })
}

@Test func mapCodexUnknownDurationsKeepPositionalFallback() throws {
    let json = """
        {"rate_limit":{
        "primary_window":{"used_percent":12,"limit_window_seconds":86400,"reset_at":1738300000},
        "secondary_window":{"used_percent":34,"limit_window_seconds":2592000,"reset_at":1738900000}}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    let fiveHour = try #require(report.windows.first { $0.label == "5-hour window" })
    let sevenDay = try #require(report.windows.first { $0.label == "7-day window" })

    #expect(fiveHour.usedPercent == 12)
    #expect(sevenDay.usedPercent == 34)
}

@Test func mapCodexExtraUsageShowsCreditBalance() throws {
    let json = """
        {"plan_type":"pro",
        "rate_limit":{"primary_window":{"used_percent":0,"reset_at":1780254481},"secondary_window":{"used_percent":0,"reset_at":1780841281}},
        "credits":{"has_credits":true,"unlimited":false,"overage_limit_reached":false,"balance":"250"},
        "spend_control":{"reached":false,"individual_limit":null}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    #expect(report.credits == nil)
    #expect(report.notes == [QuotaNote(label: QuotaHelpers.extraUsageLabel, value: "250 credits")])
}

@Test func mapChatGptSurfacesNotesAndAdditionalWindows() throws {
    let json = """
        {"user_id":"user-x","account_id":"acc","email":"a@b.com","plan_type":"prolite",
        "rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":0,"reset_at":1780254481},"secondary_window":{"used_percent":0,"reset_at":1780841281}},
        "code_review_rate_limit":null,
        "additional_rate_limits":[{"limit_name":"GPT-5.3-Codex-Spark","metered_feature":"codex_bengalfox","rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":0,"limit_window_seconds":18000,"reset_at":1780254481},"secondary_window":{"used_percent":0,"limit_window_seconds":604800,"reset_at":1780841281}}}],
        "credits":{"has_credits":false,"unlimited":false,"overage_limit_reached":false,"balance":"0","approx_local_messages":[0,0],"approx_cloud_messages":[0,0]},
        "spend_control":{"reached":false,"individual_limit":null},
        "rate_limit_reached_type":null,"promo":null,"referral_beacon":null,"rate_limit_reset_credits":{"available_count":0}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    // Additional per-model limits live in additionalWindows (opt-in display), not the main windows.
    #expect(report.additionalWindows.contains { $0.label == "GPT-5.3-Codex-Spark (5h)" })
    #expect(report.additionalWindows.contains { $0.label == "GPT-5.3-Codex-Spark (7d)" })
    #expect(!report.windows.contains { $0.label.contains("Spark") })
    // D7: healthy state hides the boolean status notes; only extra usage remains, and `has_credits` false reads as disabled.
    #expect(report.notes == [QuotaNote(label: QuotaHelpers.extraUsageLabel, value: "disabled")])
}

@Test func mapCodexRoutesWeeklyOnlyAdditionalWindowByDuration() throws {
    let json = """
        {"additional_rate_limits":[{
        "limit_name":"GPT-5.3-Codex-Spark",
        "rate_limit":{"primary_window":{"used_percent":7,"limit_window_seconds":604800,"reset_at":1780841281},"secondary_window":null}
        }]}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)

    #expect(report.additionalWindows.count == 1)
    #expect(report.additionalWindows.first?.label == "GPT-5.3-Codex-Spark (7d)")
    #expect(report.additionalWindows.first?.usedPercent == 7)
}

@Test func mapCodexSurfacesRateLimitResetCreditCount() throws {
    let json = """
        {"plan_type":"plus",
        "rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":0,"reset_at":1780254481},"secondary_window":{"used_percent":0,"reset_at":1780841281}},
        "credits":{"has_credits":false,"unlimited":false,"overage_limit_reached":false,"balance":"0"},
        "spend_control":{"reached":false,"individual_limit":null},
        "rate_limit_reset_credits":{"available_count":2}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    // Extra usage comes before the resets, the same order as Claude.
    #expect(
        report.notes == [
            QuotaNote(label: QuotaHelpers.extraUsageLabel, value: "disabled"),
            QuotaNote(label: QuotaHelpers.rateLimitResetsLabel, value: "2 available")
        ])
}

@Test func mapChatGptSurfacesStatusNotesOnlyWhenLimited() throws {
    let json = """
        {"plan_type":"pro",
        "rate_limit":{"allowed":false,"limit_reached":true,"primary_window":{"used_percent":100,"reset_at":1780254481},"secondary_window":{"used_percent":50,"reset_at":1780841281}},
        "code_review_rate_limit":{"primary_window":{"used_percent":10,"limit_window_seconds":604800,"reset_at":1780841281},"secondary_window":{"used_percent":5,"limit_window_seconds":18000,"reset_at":1780254481}},
        "credits":{"has_credits":true,"unlimited":true,"overage_limit_reached":true,"balance":"12.5"},
        "spend_control":{"reached":true,"individual_limit":{"limit":"500","used":"500","remaining":"0","used_percent":100,"reset_at":1780841281}},
        "rate_limit_reached_type":"secondary","promo":null}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    #expect(report.notes.contains { $0.label == "Rate limited" })
    #expect(report.notes.contains { $0.label == "Limit reached" })
    #expect(report.notes.contains { $0.label == "Rate limit type" && $0.value == "weekly limit" })
    #expect(report.notes.contains { $0.label == "Unlimited credits" })
    #expect(report.notes.contains { $0.label == "Overage limit reached" })
    #expect(report.notes.contains { $0.label == "Spend control reached" })
    #expect(report.windows.first { $0.label == "Spend limit" }?.usedPercent == 100)
    let fiveHourReview = try #require(report.windows.first { $0.label == "Code review (5h)" })
    let sevenDayReview = try #require(report.windows.first { $0.label == "Code review (7d)" })
    #expect(fiveHourReview.usedPercent == 5)
    #expect(sevenDayReview.usedPercent == 10)
}

@Test func mapClaudeSurfacesExtraUsageNoteAndExcludesSensitive() {
    let response = ClaudeQuotaProvider.ClaudeUsageResponse(
        fiveHour: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 0, resetsAt: "2026-05-31T17:40:00.947309+00:00"),
        sevenDay: ClaudeQuotaProvider.ClaudeUsageWindow(utilization: 3, resetsAt: "2026-06-05T09:00:00.947345+00:00"),
        extraUsage: ClaudeQuotaProvider.ClaudeExtraUsage(
            isEnabled: false,
            usedCredits: nil,
            monthlyLimit: nil,
            utilization: nil,
            currency: nil
        )
    )
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "pro")
    #expect(report.notes.contains { $0.label == "Extra usage" && $0.value == "disabled" })
    #expect(report.credits == nil)
    #expect(!report.notes.contains { $0.label.contains("currency") || $0.label.contains("disabled_reason") })
    // Microsecond-precision resets_at parses to a real date (no "resets unknown").
    #expect(report.windows.first { $0.label == "7-day window" }?.resetsAt != nil)
}

@Test func parseRFC3339ParsesFractionalSeconds() {
    #expect(QuotaHelpers.parseRFC3339UTC("2026-06-05T09:00:00.947345+00:00") != nil)
    #expect(QuotaHelpers.parseRFC3339UTC("2026-06-05T09:00:00.123Z") != nil)
    #expect(QuotaHelpers.parseRFC3339UTC("2026-06-05T09:00:00Z") != nil)
}

@Test func quotaAuthErrorIgnoresResetAtSubstring() {
    let decodeError = TokenTorchError.message("Invalid GET response: {\"reset_at\":1780403740}")
    #expect(QuotaHTTP.isQuotaAuthError(decodeError, policy: .standard) == false)
    let authError = TokenTorchError.message("GET failed (403): forbidden")
    #expect(QuotaHTTP.isQuotaAuthError(authError, policy: .standard) == true)
}

@Test func decodeOpenAICostAmountFromString() throws {
    let json = """
        {"value":"0.003776000000000000000000000000000000","currency":"usd"}
        """
    let amount = try JSONDecoder().decode(OpenAIOrgProvider.CostAmount.self, from: Data(json.utf8))
    #expect(abs(amount.value - 0.003776) < 0.000001)
}

@Test func decodeOpenAICostAmountScientificZero() throws {
    let json = #"{"value":"0E-6176","currency":"usd"}"#
    let amount = try JSONDecoder().decode(OpenAIOrgProvider.CostAmount.self, from: Data(json.utf8))
    #expect(amount.value == 0)
}

@Test func openAICostLineItemAggregatesTokenCostsByModel() {
    #expect(OpenAIOrgProvider.costAggregationLabel(for: "chat-latest , input") == "chat-latest")
    #expect(OpenAIOrgProvider.costAggregationLabel(for: "chat-latest, output") == "chat-latest")
    #expect(OpenAIOrgProvider.costAggregationLabel(for: "gpt-4.1, cached input tokens") == "gpt-4.1")
    #expect(OpenAIOrgProvider.costAggregationLabel(for: "web search calls") == "web search calls")
}

@Test func keychainResetTargetsOnlyTokenTorchServices() {
    #expect(TokenTorchKeychainMaintenance.isTokenTorchService("com.tokentorch.keys.claude.adminKey"))
    #expect(TokenTorchKeychainMaintenance.isTokenTorchService("com.tokentorch.vendor.cursor.oauth"))
    // Vendor-owned items must never be considered Token Torch's.
    #expect(!TokenTorchKeychainMaintenance.isTokenTorchService("Claude Code-credentials-bde0ee9f"))
    #expect(!TokenTorchKeychainMaintenance.isTokenTorchService("Codex Auth"))
    #expect(!TokenTorchKeychainMaintenance.isTokenTorchService("cursor-access-token"))
    #expect(!TokenTorchKeychainMaintenance.isTokenTorchService(""))
    #expect(!TokenTorchKeychainMaintenance.isTokenTorchService("com.burn.keys.claude.adminKey"))
}

@Test func appKeychainStoreRoundTrip() throws {
    let store = InMemoryAppKeychainStore()
    try store.save(provider: .claude, kind: .adminKey, value: "sk-test-admin")
    let loaded = try store.load(provider: .claude, kind: .adminKey)
    #expect(loaded == "sk-test-admin")
}

@Test func vendorCredentialCacheInvalidateProvider() {
    let session = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    VendorCredentialCache.storeClaude(session)
    #expect(VendorCredentialCache.claudeSession() != nil)
    VendorCredentialCache.invalidate(provider: .claude)
    #expect(VendorCredentialCache.claudeSession() == nil)
}

@Test func ensureImportedSkipsWhenQuotaDisabled() async throws {
    try await VendorCredentialImporter.ensureImported(provider: .cursor, quotaEnabled: false)
}

@Test func ensureImportedForEnabledProvidersSkipsDisabledProviders() async throws {
    var preferences = ProviderPreferences()
    preferences.claude = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    preferences.codex = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    preferences.cursor = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    try await VendorCredentialImporter.ensureImportedForEnabledProviders(preferences: preferences)
}

@Test func ensureImportedForEnabledProvidersNonInteractiveSkipsDisabledProviders() async throws {
    var preferences = ProviderPreferences()
    preferences.claude = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    preferences.codex = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    preferences.cursor = ProviderModeFlags(subscriptionQuotaEnabled: false, orgBillingEnabled: false)
    try await VendorCredentialImporter.ensureImportedForEnabledProviders(preferences: preferences, interactive: false)
}

@Test func resetAndReimportWithQuotaDisabledOnlyResets() async throws {
    try await VendorCredentialImporter.resetAndReimport(provider: .cursor, quotaEnabled: false, interactive: false)
}

@Test func requireUsableSessionThrowsForExpiredToken() {
    let expired = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: 1,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    #expect(throws: TokenTorchError.self) {
        try QuotaHTTP.requireUsableSession(expired, provider: "Claude Code", vendorAction: "Re-login with Claude Code (/login).")
    }
}

@Test func requireUsableSessionAllowsTokenWithoutExpiry() throws {
    let session = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    try QuotaHTTP.requireUsableSession(session, provider: "Claude Code", vendorAction: "Re-login with Claude Code (/login).")
}

@Test func usableSessionKeepsUsableSessionWithoutReimporting() async throws {
    let session = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    var reimported = false

    let resolved = try await QuotaHTTP.usableSession(
        session,
        provider: "Claude Code",
        vendorAction: "Re-login with Claude Code (/login)."
    ) {
        reimported = true
        return session
    }

    #expect(resolved.accessToken == "access")
    #expect(reimported == false)
}

@Test func usableSessionReimportsExpiredSessionBeforeRequest() async throws {
    let expired = OAuthSession(
        accessToken: "old",
        refreshToken: "old-refresh",
        expiresAt: 1,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    let fresh = OAuthSession(
        accessToken: "new",
        refreshToken: "new-refresh",
        expiresAt: nil,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: "Claude Code-credentials-test")
    )
    var reimportCount = 0

    let resolved = try await QuotaHTTP.usableSession(
        expired,
        provider: "Claude Code",
        vendorAction: "Re-login with Claude Code (/login)."
    ) {
        reimportCount += 1
        return fresh
    }

    #expect(resolved.accessToken == "new")
    #expect(resolved.source == .claudeKeychain(service: "Claude Code-credentials-test"))
    #expect(reimportCount == 1)
}

@Test func usableSessionPropagatesReauthenticationCancellation() async {
    let expired = OAuthSession(
        accessToken: "old",
        refreshToken: "old-refresh",
        expiresAt: 1,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )

    do {
        _ = try await QuotaHTTP.usableSession(
            expired,
            provider: "Claude Code",
            vendorAction: "Re-login with Claude Code (/login)."
        ) {
            throw CancellationError()
        }
        Issue.record("Expected reauthentication cancellation.")
    }
    catch is CancellationError {
        return
    }
    catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func needsAuthorizationErrorMentionsProviderAndRefresh() {
    let description = TokenTorchError.needsAuthorization(provider: .claude).errorDescription ?? ""
    #expect(description.contains("Claude"))
    #expect(description.contains("Refresh"))
}

@Test func freshestPrefersLaterExpiryOverStaleSameServiceItem() {
    // Mirrors the real bug: a stale leftover item (account "burn") shadowing Claude Code's live
    // login under the same Keychain service. The freshest (future-expiry) session must win.
    let stale = OAuthSession(
        accessToken: "stale",
        refreshToken: "refresh",
        expiresAt: 1_779_815_162_327,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: "Claude Code-credentials-bde0ee9f")
    )
    let live = OAuthSession(
        accessToken: "live",
        refreshToken: "refresh",
        expiresAt: 1_780_260_684_949,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .claudeKeychain(service: "Claude Code-credentials-bde0ee9f")
    )
    #expect(VendorCredentialsReader.freshest([stale, live])?.accessToken == "live")
    #expect(VendorCredentialsReader.freshest([live, stale])?.accessToken == "live")
    #expect(VendorCredentialsReader.freshest([]) == nil)
}

@Test func sessionIsUsableHonorsExpiry() {
    let expired = OAuthSession(
        accessToken: "access",
        refreshToken: "refresh",
        expiresAt: 1,
        accountID: nil,
        subscriptionType: nil,
        rateLimitTier: nil,
        source: .tokenTorchCopy
    )
    #expect(VendorCredentialsReader.sessionIsUsable(expired) == false)
}

@Test func planBrandingMapsChatGptCodesToBrandNames() {
    #expect(PlanBranding.chatGPT("go") == "Go")
    #expect(PlanBranding.chatGPT("plus") == "Plus")
    #expect(PlanBranding.chatGPT("prolite") == "Pro 100")
    #expect(PlanBranding.chatGPT("pro") == "Pro 200")
    #expect(PlanBranding.chatGPT("promax") == "Pro 500")
    #expect(PlanBranding.chatGPT("self_serve_business_prolite") == "Business Premium")
    #expect(PlanBranding.chatGPT("team") == "Team")
    #expect(PlanBranding.chatGPT("quorum") == "Quorum")  // unknown -> capitalized fallback
    #expect(PlanBranding.chatGPT(nil) == nil)
}

@Test func planBrandingMapsClaudeMaxAndUltra() {
    #expect(PlanBranding.claude(subscriptionType: "pro", rateLimitTier: nil) == "Pro")
    #expect(PlanBranding.claude(subscriptionType: "max", rateLimitTier: nil) == "Max")
    #expect(PlanBranding.claude(subscriptionType: "max", rateLimitTier: "default_claude_max_5x") == "Max")
    #expect(PlanBranding.claude(subscriptionType: "max", rateLimitTier: "default_claude_max_20x") == "Ultra")
    #expect(PlanBranding.claude(subscriptionType: "max", rateLimitTier: "default_claude_ultra") == "Ultra")
    #expect(PlanBranding.claude(subscriptionType: "ultra", rateLimitTier: nil) == "Ultra")
    #expect(PlanBranding.claude(subscriptionType: "team", rateLimitTier: "default_claude_max_5x") == "Team")
    #expect(PlanBranding.claude(subscriptionType: nil, rateLimitTier: nil) == nil)
}

@Test func planBrandingMapsMonthlyPrices() {
    #expect(PlanBranding.chatGPTPrice("go") == "$8/mo")
    #expect(PlanBranding.chatGPTPrice("plus") == "$20/mo")
    #expect(PlanBranding.chatGPTPrice("prolite") == "$100/mo")
    #expect(PlanBranding.chatGPTPrice("pro") == "$200/mo")
    #expect(PlanBranding.chatGPTPrice("promax") == "$500/mo")
    #expect(PlanBranding.chatGPTPrice("self_serve_business_prolite") == nil)
    #expect(PlanBranding.chatGPTPrice("team") == nil)
    #expect(PlanBranding.chatGPTPrice("free") == nil)
    #expect(PlanBranding.chatGPTPrice(nil) == nil)

    #expect(PlanBranding.claudePrice(subscriptionType: "pro", rateLimitTier: nil) == "$20/mo")
    #expect(PlanBranding.claudePrice(subscriptionType: "max", rateLimitTier: "default_claude_max_5x") == "$100/mo")
    #expect(PlanBranding.claudePrice(subscriptionType: "max", rateLimitTier: "default_claude_max_20x") == "$200/mo")
    #expect(PlanBranding.claudePrice(subscriptionType: "max", rateLimitTier: "default_claude_ultra") == "$200/mo")
    #expect(PlanBranding.claudePrice(subscriptionType: "ultra", rateLimitTier: nil) == "$200/mo")
    #expect(PlanBranding.claudePrice(subscriptionType: "max", rateLimitTier: nil) == nil)
    #expect(PlanBranding.claudePrice(subscriptionType: "team", rateLimitTier: nil) == nil)
}

@Test func planBrandingMapsMonthlyEuroPrices() {
    #expect(PlanBranding.chatGPTPriceEUR("go") == 8)
    #expect(PlanBranding.chatGPTPriceEUR("plus") == 23)
    #expect(PlanBranding.chatGPTPriceEUR("prolite") == 103)
    #expect(PlanBranding.chatGPTPriceEUR("pro") == 229)
    #expect(PlanBranding.chatGPTPriceEUR("promax") == 510)
    #expect(PlanBranding.chatGPTPriceEUR("team") == nil)
    #expect(PlanBranding.chatGPTPriceEUR(nil) == nil)

    #expect(PlanBranding.claudePriceEUR(subscriptionType: "pro", rateLimitTier: nil) == 21.42)
    #expect(PlanBranding.claudePriceEUR(subscriptionType: "max", rateLimitTier: "default_claude_max_5x") == 107.10)
    #expect(PlanBranding.claudePriceEUR(subscriptionType: "max", rateLimitTier: "default_claude_max_20x") == 214.20)
    #expect(PlanBranding.claudePriceEUR(subscriptionType: "ultra", rateLimitTier: nil) == 214.20)
    #expect(PlanBranding.claudePriceEUR(subscriptionType: "max", rateLimitTier: nil) == nil)
    #expect(PlanBranding.claudePriceEUR(subscriptionType: "team", rateLimitTier: nil) == nil)
}

@Test func completedDayBoundaryIsUTCMidnight() throws {
    let formatter = ISO8601DateFormatter()
    let lastSecond = try #require(formatter.date(from: "2027-01-01T23:59:59Z"))
    let nextDay = try #require(formatter.date(from: "2027-01-02T00:00:00Z"))
    #expect(DateRange.hasCompletedDay(since: "2027-01-01", now: lastSecond) == false)
    #expect(DateRange.hasCompletedDay(since: "2027-01-01", now: nextDay) == true)
    #expect(DateRange.hasCompletedDay(since: "2026-12-31", now: lastSecond) == true)
}

@Test func anthropicCostReportSkipsRequestOnFirstDayOfPeriod() async throws {
    // Without the early return this would reach the network with a fake key and throw.
    let now = try #require(ISO8601DateFormatter().date(from: "2027-01-01T09:37:37Z"))
    let report = try await AnthropicOrgProvider.fetchOrgReport(
        adminKey: "test", startDate: "2027-01-01", endDate: "2027-01-31", workspaceID: nil, now: now
    )
    #expect(report.isAwaitingFirstDay == true)
    #expect(report.costRows.isEmpty == true)
}

@Test func anthropicCostReportAggregatesBilledCentsPerModel() throws {
    let page = """
        {"data":[{"starting_at":"2026-12-01T00:00:00Z","ending_at":"2026-12-02T00:00:00Z","results":[
          {"amount":"1000","currency":"USD","model":"claude-opus-5-5","description":"Claude Opus 5.5 Usage - Input Tokens","cost_type":"tokens","token_type":"uncached_input_tokens","workspace_id":null},
          {"amount":"2500.5","currency":"USD","model":"claude-opus-5-5","description":"Claude Opus 5.5 Usage - Output Tokens","cost_type":"tokens","token_type":"output_tokens","workspace_id":"wrkspc_a"},
          {"amount":"40","currency":"USD","model":"claude-opus-5-5","description":"Claude Opus 5.5 Usage - Input Tokens","cost_type":"tokens","token_type":"cache_creation.ephemeral_1h_input_tokens","workspace_id":"wrkspc_a"},
          {"amount":"300","currency":"USD","model":"claude-fable-5-2","description":"Claude Fable 5.2 Usage - Output Tokens","cost_type":"tokens","token_type":"output_tokens","workspace_id":"wrkspc_b"},
          {"amount":"120","currency":"USD","model":null,"description":"Web Search Usage","cost_type":"web_search","token_type":null,"workspace_id":"wrkspc_a"},
          {"amount":"0","currency":"USD","model":"claude-haiku-5-5","description":"Claude Haiku 5.5 Usage - Input Tokens","cost_type":"tokens","token_type":"uncached_input_tokens","workspace_id":null}
        ]}],"has_more":false,"next_page":null}
        """
    let decoded = try JSONDecoder().decode(AnthropicOrgProvider.CostPage.self, from: Data(page.utf8))
    let results = decoded.data.flatMap(\.results)

    let organization = AnthropicOrgProvider.aggregateCosts(results, workspaceID: nil)
    #expect(organization.count == 3)
    #expect(abs((organization["claude-opus-5-5"] ?? 0) - 35.405) < 0.0001)
    #expect(organization["claude-fable-5-2"] == 3)
    #expect(organization["Web Search Usage"] == 1.2)

    #expect(AnthropicOrgProvider.aggregateCosts(results, workspaceID: "default") == ["claude-opus-5-5": 10])
    let workspace = AnthropicOrgProvider.aggregateCosts(results, workspaceID: "wrkspc_a")
    #expect(abs((workspace["claude-opus-5-5"] ?? 0) - 25.405) < 0.0001)
    #expect(workspace["Web Search Usage"] == 1.2)
    #expect(workspace["claude-fable-5-2"] == nil)
}

@Test func githubPATValidationForCopilot() throws {
    #expect(GitHubPersonalAccessToken.classify("ghp_abc") == .classic)
    #expect(GitHubPersonalAccessToken.classify("github_pat_abc") == .fineGrained)
    #expect(GitHubPersonalAccessToken.normalize("  github_pat_x  ") == "github_pat_x")

    #expect(throws: TokenTorchError.self) {
        try GitHubPersonalAccessToken.validateForCopilot("ghp_classic_token")
    }

    let validated = try GitHubPersonalAccessToken.validateForCopilot("github_pat_test")
    #expect(validated == "github_pat_test")
}

@Test func planBrandingCopilotNamesAndPrices() {
    #expect(PlanBranding.copilot(copilotPlan: "individual_max", accessTypeSKU: "max_monthly_subscriber_quota") == "Max")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual_max", accessTypeSKU: "max_monthly_subscriber_quota") == "$100/mo")
    #expect(PlanBranding.copilot(copilotPlan: "pro", accessTypeSKU: nil) == "Pro")
    #expect(PlanBranding.copilotPrice(copilotPlan: "pro", accessTypeSKU: nil) == "$10/mo")
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: "free_limited_copilot") == "Free")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: "free_limited_copilot") == nil)
    #expect(PlanBranding.copilot(copilotPlan: "unknown_tier", accessTypeSKU: nil) == "Unknown_Tier")
}

@Test func planBrandingCopilotReadsSKUForIndividualPlan() {
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: "monthly_subscriber_quota") == "Pro")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: "monthly_subscriber_quota") == "$10/mo")
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: "yearly_subscriber_quota") == "Pro")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: "yearly_subscriber_quota") == "$10/mo")
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: "plus_yearly_subscriber_quota") == "Pro+")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: "plus_yearly_subscriber_quota") == "$39/mo")
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: "free_educational_quota") == "Student")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: "free_educational_quota") == nil)
    #expect(PlanBranding.copilot(copilotPlan: "individual", accessTypeSKU: nil) == "Individual")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual", accessTypeSKU: nil) == nil)
}

@Test func planBrandingCopilotIndividualProIsProPlus() {
    #expect(PlanBranding.copilot(copilotPlan: "individual_pro", accessTypeSKU: "plus_monthly_subscriber_quota") == "Pro+")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual_pro", accessTypeSKU: "plus_monthly_subscriber_quota") == "$39/mo")
    #expect(PlanBranding.copilot(copilotPlan: "individual_pro", accessTypeSKU: "monthly_subscriber_quota") == "Pro+")
    #expect(PlanBranding.copilotPrice(copilotPlan: "individual_pro", accessTypeSKU: "monthly_subscriber_quota") == "$39/mo")
}

@Test func copilotSnapshotSkipsUnlimitedGroups() {
    let unlimited = CopilotQuotaProvider.CopilotQuotaSnapshot(unlimited: true, entitlement: 0, remaining: 0, percentRemaining: 100)
    #expect(CopilotQuotaProvider.snapshotUsedPercent(unlimited) == nil)

    let placeholder = CopilotQuotaProvider.CopilotQuotaSnapshot(unlimited: false, entitlement: 0, remaining: 0)
    #expect(CopilotQuotaProvider.snapshotUsedPercent(placeholder) == nil)

    let freePremium = CopilotQuotaProvider.CopilotQuotaSnapshot(unlimited: false, entitlement: 0, remaining: 0, percentRemaining: 0)
    #expect(CopilotQuotaProvider.snapshotUsedPercent(freePremium) == nil)

    let premium = CopilotQuotaProvider.CopilotQuotaSnapshot(
        unlimited: false, entitlement: 20000, remaining: 19333, percentRemaining: 96.6
    )
    #expect(CopilotQuotaProvider.snapshotUsedPercent(premium) == 3.4)
}

@Test func mapCopilotIncludesAllFiniteQuotaGroups() {
    let response = CopilotQuotaProvider.CopilotUserResponse(
        quotaSnapshots: [
            "chat": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: false, entitlement: 1000, remaining: 950, quotaRemaining: 950, percentRemaining: 95
            ),
            "completions": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: false, entitlement: 5000, remaining: 4000, quotaRemaining: 4000, percentRemaining: 80
            ),
            "premium_interactions": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: true, entitlement: 0, remaining: 0
            )
        ]
    )
    let report = CopilotQuotaProvider.mapUsage(response)
    #expect(report.windows.map(\.label) == [CopilotQuotaLabels.chatWindowLabel, CopilotQuotaLabels.completionsWindowLabel])
}

@Test func mapCopilotIndividualMaxUsage() {
    let response = CopilotQuotaProvider.CopilotUserResponse(
        copilotPlan: "individual_max",
        accessTypeSKU: "max_monthly_subscriber_quota",
        assignedDate: "2026-06-01T15:12:42+02:00",
        quotaResetDateUTC: "2026-07-01T00:00:00.000Z",
        quotaSnapshots: [
            "chat": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: true, entitlement: 0, remaining: 0, percentRemaining: 100
            ),
            "completions": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: true, entitlement: 0, remaining: 0, percentRemaining: 100
            ),
            "premium_interactions": CopilotQuotaProvider.CopilotQuotaSnapshot(
                unlimited: false,
                entitlement: 20000,
                remaining: 19333,
                quotaRemaining: 19333.4,
                percentRemaining: 96.6,
                overageCount: 0,
                overagePermitted: true
            )
        ]
    )
    let report = CopilotQuotaProvider.mapUsage(response)
    #expect(report.provider == "Copilot")
    #expect(report.planTier == "Max")
    #expect(report.planPrice == "$100/mo")
    #expect(report.windows.count == 1)
    let aiCredits = report.windows.first { $0.label == CopilotQuotaLabels.monthlyWindowLabel }
    #expect(aiCredits?.entitlement == 20000)
    #expect(aiCredits?.remaining == 19333)
    #expect(aiCredits?.quotaRemaining == 19333.4)
    #expect(aiCredits?.percentRemaining == 96.6)
    #expect(aiCredits?.overagePermitted == true)
    #expect(aiCredits?.overageCount == 0)
    #expect(report.credits == nil)
    #expect(aiCredits?.resetsAt == QuotaHelpers.parseRFC3339UTC("2026-07-01T00:00:00.000Z"))
    let items = CopilotQuotaLabels.displayItems(aiCredits!)
    #expect(
        items.map(\.label) == [
            "Entitlement", "Usage", "Extra usage"
        ])
    #expect(items.first(where: { $0.label == "Entitlement" })?.value == "20000 credits")
    #expect(items.first(where: { $0.label == "Usage" })?.value == "667 credits")
    #expect(items.first(where: { $0.label == "Extra usage" })?.value == "enabled")
}

@Test func usageLevelBandsUseExclusiveUpperBounds() {
    #expect(UsageLevel.level(forPercent: 0) == .low)
    #expect(UsageLevel.level(forPercent: 49.9) == .low)
    #expect(UsageLevel.level(forPercent: 50) == .moderate)
    #expect(UsageLevel.level(forPercent: 74.9) == .moderate)
    #expect(UsageLevel.level(forPercent: 75) == .high)
    #expect(UsageLevel.level(forPercent: 86.9) == .high)
    #expect(UsageLevel.level(forPercent: 87) == .severe)
    #expect(UsageLevel.level(forPercent: 94.9) == .severe)
    #expect(UsageLevel.level(forPercent: 95) == .critical)
    #expect(UsageLevel.level(forPercent: 100) == .critical)
    // Copilot counts overage past the cap; it stays in the top band rather than wrapping.
    #expect(UsageLevel.level(forPercent: 140) == .critical)
}

@Test func usageBarIsHiddenBelowOnePercent() {
    #expect(UsageBarMetrics.showsBar(forPercent: 0) == false)
    #expect(UsageBarMetrics.showsBar(forPercent: 0.9) == false)
    #expect(UsageBarMetrics.showsBar(forPercent: 1) == true)
    #expect(UsageBarMetrics.showsBar(forPercent: 83.3) == true)
    #expect(UsageBarMetrics.showsBar(forPercent: -5) == false)
}

@Test func usageBarFillFractionClampsOutsideTheCap() {
    #expect(UsageBarMetrics.fillFraction(forPercent: 0) == 0)
    #expect(UsageBarMetrics.fillFraction(forPercent: 62) == 0.62)
    #expect(UsageBarMetrics.fillFraction(forPercent: 100) == 1)
    #expect(UsageBarMetrics.fillFraction(forPercent: 105) == 1)
    #expect(UsageBarMetrics.fillFraction(forPercent: -3) == 0)
}

@Test func creditsPercentMatchesThePercentageTheRowPrints() {
    let credits = CreditsInfo(
        usedCents: 2_500,
        limitCents: 10_000,
        currency: "USD",
        balanceUSD: nil,
        utilizationPercent: nil
    )
    #expect(credits.cappedUsedPercent == 25)
    // A balance row states an amount, not a share of a cap, so it carries no bar.
    let balance = CreditsInfo(
        usedCents: 0,
        limitCents: 0,
        currency: "USD",
        balanceUSD: 12.5,
        utilizationPercent: nil
    )
    #expect(balance.cappedUsedPercent == nil)
}

@Test func copilotQuotaLabelsIncludesOverageFieldsWhenUsedPositive() {
    let window = QuotaWindow(
        label: CopilotQuotaLabels.monthlyWindowLabel,
        usedPercent: 105,
        resetsAt: nil,
        entitlement: 20000,
        remaining: 0,
        quotaRemaining: 0,
        percentRemaining: 0,
        overageCount: 500,
        overagePermitted: true
    )
    let items = CopilotQuotaLabels.displayItems(window)
    #expect(items.contains(where: { $0.label == "Extra usage used" && $0.value == "500 credits" }))
    #expect(items.contains(where: { $0.label == "Extra usage" && $0.value == "enabled" }))
}

@Test func mapCopilotFreeTierFromLiveShape() throws {
    let json = """
        {"copilot_plan":"individual","access_type_sku":"free_limited_copilot","quota_reset_date_utc":"2027-01-01T00:00:00.000Z","quota_snapshots":{
        "chat":{"overage_count":0,"overage_permitted":false,"percent_remaining":91.0,"unlimited":false,"has_quota":true,"credits_used":0,"remaining":182,"entitlement":200},
        "completions":{"overage_count":0,"overage_permitted":false,"percent_remaining":100.0,"unlimited":false,"has_quota":true,"credits_used":0,"remaining":2000,"entitlement":2000},
        "premium_interactions":{"overage_count":0,"overage_permitted":false,"percent_remaining":0.0,"unlimited":false,"has_quota":false,"credits_used":0,"remaining":0,"entitlement":0}}}
        """
    let response = try JSONDecoder().decode(CopilotQuotaProvider.CopilotUserResponse.self, from: Data(json.utf8))
    let report = CopilotQuotaProvider.mapUsage(response)
    #expect(report.planTier == "Free")
    #expect(report.windows.map(\.label) == [CopilotQuotaLabels.chatWindowLabel, CopilotQuotaLabels.completionsWindowLabel])
    #expect(report.windows.map(\.usedPercent) == [9, 0])
    #expect(report.windows.allSatisfy { $0.resetsAt == QuotaHelpers.parseRFC3339UTC("2027-01-01T00:00:00.000Z") })
    #expect(report.notes.isEmpty == true)
    #expect(report.rawMessage == nil)
    let labels = report.windows.flatMap(CopilotQuotaLabels.displayItems).map(\.label)
    #expect(labels.contains { $0.hasPrefix(QuotaHelpers.extraUsageLabel) } == false)
}

// MARK: - Usage-threshold alerts

@Test func usageLevelThresholdPercentsMatchTheBands() {
    #expect(UsageLevel.low.thresholdPercent == 0)
    #expect(UsageLevel.moderate.thresholdPercent == 50)
    #expect(UsageLevel.high.thresholdPercent == 75)
    #expect(UsageLevel.severe.thresholdPercent == 87)
    #expect(UsageLevel.critical.thresholdPercent == 95)
    #expect(UsageLevel.low < .moderate)
    #expect(UsageLevel.high < .severe)
    #expect(UsageLevel.severe < .critical)
    #expect((UsageLevel.high < .high) == false)
}

private func makeClaudeQuota(fablePercent: Double? = nil) -> SubscriptionQuotaReport {
    var quota = SubscriptionQuotaReport.forProvider("Claude")
    quota.windows = [
        QuotaWindow(label: "5-hour limit", usedPercent: 40, resetsAt: nil)
    ]
    if let fablePercent {
        quota.windows.append(
            QuotaWindow(label: QuotaWindowLabel.claudeFableShare, usedPercent: fablePercent, resetsAt: nil))
    }
    return quota
}

@Test func cappedUsageRowKeysDisambiguateDuplicateLabels() {
    var quota = SubscriptionQuotaReport.forProvider("Codex")
    quota.additionalWindows = [
        QuotaWindow(label: "Additional (5h)", usedPercent: 40, resetsAt: nil),
        QuotaWindow(label: "Additional (5h)", usedPercent: 90, resetsAt: nil)
    ]
    var prefs = ProviderPreferences()
    prefs.showAdditionalModelUsage = true

    let rows = CappedUsageRows.rows(provider: .codex, quota: quota, preferences: prefs)
    #expect(rows.count == 2)
    let keys = Set(rows.map(\.key.storageKey))
    #expect(keys.count == 2)
    #expect(rows.first?.key.occurrence == 0)
    #expect(rows.last?.key.occurrence == 1)
}

@Test func cappedUsageRowsHonorDisplayPreferenceGates() {
    let quota = makeClaudeQuota(fablePercent: 90)
    var prefs = ProviderPreferences()

    prefs.showClaudeFableUsage = false
    let hidden = CappedUsageRows.rows(provider: .claude, quota: quota, preferences: prefs)
    #expect(hidden.contains { $0.label == QuotaWindowLabel.claudeFableShare } == false)

    prefs.showClaudeFableUsage = true
    let shown = CappedUsageRows.rows(provider: .claude, quota: quota, preferences: prefs)
    #expect(shown.contains { $0.label == QuotaWindowLabel.claudeFableShare })
}

@Test func cappedUsageRowsSkipDisabledSections() {
    let quota = makeClaudeQuota()
    let result = AllProvidersResult(results: [
        ProviderFetchResult(provider: .claude, reports: [.subscription(quota)])
    ])
    var prefs = ProviderPreferences()
    prefs.claude.subscriptionQuotaEnabled = false

    #expect(CappedUsageRows.rows(in: result, preferences: prefs).isEmpty)
}

private func claudeRow(percent: Double, label: String = "5-hour limit") -> CappedUsageRow {
    CappedUsageRow(
        key: UsageAlertRowKey(section: ProviderSection(provider: .claude, kind: .subscription), source: .window, label: label),
        label: label,
        usedPercent: percent,
        resetsAt: nil
    )
}

@Test func usageAlertEvaluatorNotifiesOnFirstRunForRowsAboveStartLevel() {
    let section = ProviderSection(provider: .claude, kind: .subscription)
    let row = claudeRow(percent: 80)
    let outcome = UsageAlertEvaluator.evaluate(
        rows: [row],
        previous: UsageAlertState(),
        startLevel: .high,
        reportingSections: [section]
    )
    #expect(outcome.alerts.map(\.key) == [row.key])
    #expect(outcome.state[row.key] == .high)
}

@Test func usageAlertEvaluatorEscalatesWithoutRepeatingInTheSameBand() {
    let section = ProviderSection(provider: .claude, kind: .subscription)
    let key = claudeRow(percent: 80).key

    var state = UsageAlertState()
    state[key] = .high

    let stillHigh = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 82)],
        previous: state,
        startLevel: .high,
        reportingSections: [section]
    )
    #expect(stillHigh.alerts.isEmpty)

    let escalated = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 90)],
        previous: state,
        startLevel: .high,
        reportingSections: [section]
    )
    #expect(escalated.alerts.map(\.key) == [key])
    #expect(escalated.state[key] == .severe)
}

@Test func usageAlertEvaluatorReArmsAfterFallingToALowerBand() {
    let section = ProviderSection(provider: .claude, kind: .subscription)
    let key = claudeRow(percent: 80).key
    var state = UsageAlertState()
    state[key] = .high

    let reset = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 10)],
        previous: state,
        startLevel: .high,
        reportingSections: [section]
    )
    #expect(reset.alerts.isEmpty)
    #expect(reset.state[key] == nil)

    let climbedAgain = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 80)],
        previous: reset.state,
        startLevel: .high,
        reportingSections: [section]
    )
    #expect(climbedAgain.alerts.map(\.key) == [key])
}

@Test func usageAlertEvaluatorRespectsStartLevel() {
    let section = ProviderSection(provider: .claude, kind: .subscription)

    let belowSevere = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 80)],
        previous: UsageAlertState(),
        startLevel: .severe,
        reportingSections: [section]
    )
    #expect(belowSevere.alerts.isEmpty)

    let atSevere = UsageAlertEvaluator.evaluate(
        rows: [claudeRow(percent: 90)],
        previous: UsageAlertState(),
        startLevel: .severe,
        reportingSections: [section]
    )
    #expect(atSevere.alerts.count == 1)
}

@Test func usageAlertEvaluatorKeepsBandsForSectionsThatDidNotReport() {
    let key = claudeRow(percent: 80).key
    var state = UsageAlertState()
    state[key] = .critical

    // The section produced no rows this refresh (e.g. a transient error) and is absent from
    // `reportingSections`, so its stored band must survive untouched rather than being pruned.
    let outcome = UsageAlertEvaluator.evaluate(
        rows: [],
        previous: state,
        startLevel: .high,
        reportingSections: []
    )
    #expect(outcome.state[key] == .critical)
    #expect(outcome.alerts.isEmpty)
}

@Test func usageAlertStateDropsUnknownBandsInsteadOfResetting() throws {
    let json = Data(#"{"a":"high","b":"totally-new-band"}"#.utf8)
    let state = try JSONDecoder().decode(UsageAlertState.self, from: json)
    #expect(state.levels == ["a": .high])
}

@Test func usageAlertStateStoreRoundTripsThroughUserDefaults() throws {
    let defaults = try TemporaryUserDefaults.make()

    let store = UsageAlertStateStore(defaults: defaults)
    #expect(store.load() == UsageAlertState())

    var state = UsageAlertState()
    state[claudeRow(percent: 90).key] = .severe
    store.save(state)
    #expect(store.load() == state)
}

@Test func providerPreferencesUsageAlertDefaultsSurviveLegacyJSON() throws {
    let legacy = """
        {"claude":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"codex":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"cursor":{"subscriptionQuotaEnabled":true,"orgBillingEnabled":false},"refreshIntervalMinutes":15}
        """
    let prefs = try JSONDecoder().decode(ProviderPreferences.self, from: Data(legacy.utf8))
    #expect(prefs.notifyOnUsageThreshold)
    #expect(prefs.usageAlertStartLevel == .high)
}

@Test func appNotificationUsageThresholdReachedCarriesRowsAndStableIdentifier() {
    let section = ProviderSection(provider: .claude, kind: .subscription)
    let rows = [claudeRow(percent: 92, label: "7-day limit")]
    let notification = AppNotification.usageThresholdReached(section: section, rows: rows)
    #expect(notification.identifier == "token-torch.usage-threshold.\(section.id)")
    #expect(notification.title.contains(section.heading))
    #expect(notification.body.contains("7-day limit"))
    #expect(notification.body.contains("92%"))
}

@Test func jsonPrettyPrinterReindentsWithoutTouchingTokens() throws {
    let compact = #"{"five_hour":{"utilization":2.0,"resets_at":null},"note":"a, b: {\"c\"} [d]","limits":[],"scope":{},"ids":[1,2]}"#
    let expected = """
        {
          "five_hour": {
            "utilization": 2.0,
            "resets_at": null
          },
          "note": "a, b: {\\"c\\"} [d]",
          "limits": [],
          "scope": {},
          "ids": [
            1,
            2
          ]
        }

        """
    let printed = JSONPrettyPrinter.prettyPrinted(Data(compact.utf8))
    #expect(String(decoding: printed, as: UTF8.self) == expected)
}

@Test func jsonPrettyPrinterIsIdempotent() throws {
    let compact = #"{"a":[{"b":"ü\\"},{}],"c":-1.5e3}"#
    let once = JSONPrettyPrinter.prettyPrinted(Data(compact.utf8))
    #expect(JSONPrettyPrinter.prettyPrinted(once) == once)
}

@Test func mapClaudeUsageOmitsFiveHourRowForUltraWithoutSessionLimit() throws {
    // Verified Ultra accounts have no 5-hour limit (Anthropic, 2026-10-30), so the response carries no 5-hour window.
    let json = """
        {"five_hour":null,"seven_day":{"utilization":40.0,"resets_at":"2026-11-06T08:59:59.655578+00:00"}}
        """
    let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max", rateLimitTier: "default_claude_max_20x")
    #expect(report.windows.map { $0.label } == ["7-day window"])
    #expect(report.planTier == "Ultra")
    #expect(report.planPrice == "$200/mo")
}

@Test func mapClaudeUsageMapsCloudSessionCreditAsDollarWindow() throws {
    let json = """
        {"five_hour":{"utilization":0.0,"resets_at":null},
        "seven_day":{"utilization":4.0,"resets_at":"2026-10-09T08:59:59.655578+00:00"},
        "iguana_necktie":{"utilization":12.0,"resets_at":"2026-11-05T07:59:00+00:00","limit_dollars":250,"used_dollars":30.0,"remaining_dollars":220.0,"locked_reason":null}}
        """
    let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
    let credit = try #require(report.windows.first { $0.label == QuotaWindowLabel.claudeCloudSessionCredit })
    #expect(credit.dollarUsage == DollarUsage(usedCents: 3000, limitCents: 25000, remainingCents: 22000, usedPercent: 12))
    #expect(credit.cappedUsedPercent == 12)
    #expect(credit.resetsAt == QuotaHelpers.parseRFC3339UTC("2026-11-05T07:59:00Z"))
    #expect(report.windows.first { $0.label == "7-day window" }?.dollarUsage == nil)
    #expect(ReportLabels.dollarUsageLabel(try #require(credit.dollarUsage), pricing: DisplayPriceOptions(currency: .usd)) == "$30.00/$250.00 (12% used)")
}

@Test func mapClaudeUsageCountsSpendableResetGrants() throws {
    // Grant shape from a live Max response (via OpenUsage), plus spent and lapsed grants that must not count.
    let json = """
        {"cedar_ember":{"eligible":true,"at_limit":false,"exhausted":[],"grants":[
          {"id":"opus55-launch-promax-20260921","resets_total":1,"resets_left":1,"starts_at":"2026-09-22T16:00:00+00:00","ends_at":"2026-10-22T16:00:00+00:00","clears":["five_hour","seven_day"],"paused":false,"usable_now":true},
          {"id":"other","resets_total":2,"resets_left":2,"ends_at":"2026-10-12T00:00:00+00:00"},
          {"id":"spent","resets_total":1,"resets_left":0,"ends_at":"2026-10-30T00:00:00+00:00"},
          {"id":"lapsed","resets_total":1,"resets_left":1,"ends_at":"2026-09-01T00:00:00+00:00"}],
        "next_grant_id":"opus55-launch-promax-20260921"}}
        """
    let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
    let now = try #require(QuotaHelpers.parseRFC3339UTC("2026-10-04T12:00:00Z"))
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max", now: now)
    #expect(report.notes.contains {
        $0.label == QuotaHelpers.rateLimitResetsLabel && $0.value == "3 available" && $0.expiresAt == QuotaHelpers.parseRFC3339UTC("2026-10-12T00:00:00Z")
    })
}

@Test func mapClaudeUsageMarksFableOnlyResets() throws {
    // Grant shapes captured live on 2027-01-01 (Fable) and reported for a Team account (full reset).
    let fable = #"{"id":"launch-2610-fable","resets_left":1,"ends_at":"2027-03-09T07:59:00+00:00","clears":["seven_day_overage_included"],"type":"full","gives_back_weekly":true}"#
    let full = #"{"id":"full-reset-2611","resets_left":1,"clears":["five_hour","seven_day","seven_day_overage_included"],"type":"full","gives_back_weekly":false}"#
    let now = try #require(QuotaHelpers.parseRFC3339UTC("2027-01-01T12:00:00Z"))
    for (grants, expected) in [([fable, fable, fable], "3 available (Fable only)"), ([full, fable], "2 available (1 Fable only)"), ([full], "1 available")] {
        let json = #"{"cedar_ember":{"eligible":true,"grants":["# + grants.joined(separator: ",") + "]}}"
        let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
        let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max", now: now)
        #expect(report.notes.first { $0.label == QuotaHelpers.rateLimitResetsLabel }?.value == expected)
    }
}

@Test func mapCodexBusinessSpendLimit() throws {
    // Live Business response published in JLor08/op-ai-gateway issue 195; the amounts are strings.
    let json = """
        {"plan_type":"business","rate_limit":null,"code_review_rate_limit":null,"additional_rate_limits":null,
        "credits":{"has_credits":true,"unlimited":false,"overage_limit_reached":false,"balance":null,"approx_local_messages":null,"approx_cloud_messages":null},
        "spend_control":{"reached":false,"individual_limit":{"source":"group_based_spend_controls","unit":"credit","limit":"6000","used":"60","remaining":"5940",
          "used_percent":1,"remaining_percent":99,"reset_after_seconds":1938953,"reset_at":1793491200}},
        "rate_limit_reached_type":null,"promo":null,"rate_limit_reset_credits":{"available_count":0,"applicable_available_count":0}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    #expect(report.windows == [QuotaWindow(label: "Spend limit", usedPercent: 1, resetsAt: Date(timeIntervalSince1970: 1_793_491_200))])
    #expect(report.notes.isEmpty == true)
}

@Test func mapCodexReadsReachedTypeObject() throws {
    // Shape from OpenAI's Codex client: an object, not plain text.
    let kinds = [
        "rate_limit_reached": "plan limit",
        "workspace_member_credits_depleted": "workspace credits used up",
        "workspace_owner_usage_limit_reached": "workspace usage limit",
        "something_new": "something new"
    ]
    for (kind, expected) in kinds {
        let json = #"{"plan_type":"prolite","rate_limit_reached_type":{"type":"\#(kind)"}}"#
        let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
        #expect(CodexQuotaProvider.mapUsage(response).notes == [QuotaNote(label: "Rate limit type", value: expected)])
    }
}

@Test func mapClaudeUsageOmitsResetsNoteWithoutEligibleGrants() throws {
    for json in [#"{"cedar_ember":null}"#, #"{"cedar_ember":{"eligible":false,"ineligible_reason":"surface","grants":[{"resets_left":1}]}}"#] {
        let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
        let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
        #expect(report.notes.contains { $0.label == QuotaHelpers.rateLimitResetsLabel } == false)
    }
}

@Test func claudeUsageRequestOptsIntoResetGrants() {
    #expect(ClaudeQuotaProvider.usageURL.query == "cedar_ember=1")
    #expect(AppBrand.claudeUsageUserAgent.hasPrefix("claude-cli/") == true)
}

@Test func mapCodexShowsUsableResetCreditCountOnlyWhenPositive() throws {
    for (applicable, expected) in [(0, "3 available"), (1, "3 available, 1 usable now")] {
        let json = """
            {"plan_type":"prolite","rate_limit_reset_credits":{"available_count":3,"applicable_available_count":\(applicable)}}
            """
        let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
        let report = CodexQuotaProvider.mapUsage(response)
        #expect(report.notes.contains { $0.label == QuotaHelpers.rateLimitResetsLabel && $0.value == expected })
    }
}

@Test func mapCodexShowsSoonestResetCreditExpiry() throws {
    let usageJSON = """
        {"plan_type":"prolite","rate_limit_reset_credits":{"available_count":3,"applicable_available_count":0}}
        """
    let creditsJSON = """
        {"available_count":3,"total_earned_count":5,"credits":[
          {"id":"a","status":"available","expires_at":"2027-02-20T00:00:00Z"},
          {"id":"b","status":"available","expires_at":"2027-02-10T12:00:00.123456Z"},
          {"id":"c","status":"available","expires_at":null},
          {"id":"d","status":"redeemed","expires_at":"2027-01-05T00:00:00Z"},
          {"id":"e","status":"available","expires_at":"2026-12-31T00:00:00Z"}
        ]}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(usageJSON.utf8))
    let now = try #require(QuotaHelpers.parseRFC3339UTC("2027-01-01T12:00:00Z"))

    func expiry(_ json: String?) throws -> Date? {
        let list = try json.map { try JSONDecoder().decode(CodexQuotaProvider.ResetCreditList.self, from: Data($0.utf8)) }
        let report = CodexQuotaProvider.mapUsage(response, resetCredits: list, now: now)
        let note = try #require(report.notes.first { $0.label == QuotaHelpers.rateLimitResetsLabel })
        #expect(note.value == "3 available")
        return note.expiresAt
    }

    let soonest = try #require(try expiry(creditsJSON))
    let expected = try #require(QuotaHelpers.parseRFC3339UTC("2027-02-10T12:00:00Z"))
    #expect(abs(soonest.timeIntervalSince(expected)) < 1)
    // A list fetched before or after a credit changed hands, an empty one, or none at all leaves the row bare.
    #expect(try expiry(creditsJSON.replacingOccurrences(of: "\"available_count\":3", with: "\"available_count\":2")) == nil)
    #expect(try expiry("{}") == nil)
    #expect(try expiry(nil) == nil)
}

@Test func copilotQuotaLabelsIncludeOverageLimitOnlyWhenOverageEnabled() {
    func window(overagePermitted: Bool) -> QuotaWindow {
        QuotaWindow(
            label: CopilotQuotaLabels.monthlyWindowLabel,
            usedPercent: 0,
            resetsAt: nil,
            entitlement: 20000,
            remaining: 20000,
            percentRemaining: 100,
            overageCount: 0,
            overagePermitted: overagePermitted,
            overageEntitlement: 10000
        )
    }
    let enabled = CopilotQuotaLabels.displayItems(window(overagePermitted: true)).map(\.label)
    #expect(enabled.suffix(2) == ["Extra usage", "Extra usage limit"])
    #expect(CopilotQuotaLabels.displayItems(window(overagePermitted: true)).contains { $0.label == "Extra usage limit" && $0.value == "10000 credits" })
    let disabled = CopilotQuotaLabels.displayItems(window(overagePermitted: false))
    #expect(disabled.contains { $0.label == "Extra usage limit" } == false)
    #expect(disabled.contains { $0.label == "Extra usage" && $0.value == "disabled" })
}

@Test func mapCopilotDecodesOverageEntitlementFromLiveShape() throws {
    let json = """
        {"copilot_plan":"individual_max","access_type_sku":"max_monthly_subscriber_quota","quota_reset_date_utc":"2026-11-01T00:00:00.000Z",
        "quota_snapshots":{"premium_interactions":{"overage_count":0,"overage_permitted":true,"percent_remaining":100.0,"quota_id":"premium_interactions",
        "quota_remaining":20000.0,"unlimited":false,"has_quota":true,"credits_used":0,"overage_entitlement":10000,"remaining":20000,"entitlement":20000}}}
        """
    let response = try JSONDecoder().decode(CopilotQuotaProvider.CopilotUserResponse.self, from: Data(json.utf8))
    let report = CopilotQuotaProvider.mapUsage(response)
    #expect(report.windows.first?.overageEntitlement == 10000)
}

@Test func mapCopilotShowsPersonalCreditsForOrgManagedSeat() {
    func placeholder(creditsUsed: Double?) -> CopilotQuotaProvider.CopilotUserResponse {
        let bucket = CopilotQuotaProvider.CopilotQuotaSnapshot(unlimited: true, entitlement: 0, remaining: 0, overagePermitted: true, creditsUsed: creditsUsed)
        return CopilotQuotaProvider.CopilotUserResponse(copilotPlan: "business", quotaSnapshots: ["premium_interactions": bucket])
    }
    let used = CopilotQuotaProvider.mapUsage(placeholder(creditsUsed: 42.5))
    #expect(used.windows.isEmpty == true)
    #expect(used.notes == [QuotaNote(label: "AI Credits used", value: 42.5.formatted(.number.precision(.fractionLength(0 ... 2))))])
    #expect(used.rawMessage == nil)
    let unused = CopilotQuotaProvider.mapUsage(placeholder(creditsUsed: 0))
    #expect(unused.notes.isEmpty == true)
    #expect(unused.rawMessage == "Usage not exposed for this plan.")
}

@Test func mapClaudeUsageExplainsExtraUsageState() throws {
    let cases = [
        (#"{"is_enabled":false,"user_disabled":true,"spend_limit_reached":false}"#, "disabled"),
        (#"{"is_enabled":true,"used_credits":5000,"monthly_limit":5000,"spend_limit_reached":true}"#, "enabled, limit reached"),
        (#"{"is_enabled":true,"used_credits":100,"monthly_limit":5000,"spend_limit_reached":false}"#, "enabled")
    ]
    for (extraUsage, expected) in cases {
        let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(#"{"extra_usage":\#(extraUsage)}"#.utf8))
        let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max")
        #expect(report.notes.contains { $0.label == "Extra usage" && $0.value == expected })
    }
}

@Test func mapClaudeUsageCountsResetGrantsWithoutDeadline() throws {
    // Grant captured live on 2026-10-04, plus one without `ends_at` that counts but never sets the expiry.
    let json = """
        {"cedar_ember":{"eligible":true,"ineligible_reason":null,"at_limit":false,"exhausted":[],"grants":[
          {"id":"opus55-launch-promax-20260921","label":"Claude Opus 5.5 launch: one usage-limit reset for Pro and Max","resets_total":1,"resets_left":1,
          "starts_at":"2026-09-22T16:00:00+00:00","ends_at":"2026-10-22T16:00:00+00:00","clears":["five_hour","seven_day","seven_day_overage_included"],
          "paused":false,"usable_now":true,"use_requires_limit":false,"blocking":[],"arm":null},
          {"id":"evergreen","label":"No deadline","resets_left":1,"ends_at":null,"clears":["five_hour"]}],
        "next_grant_id":"opus55-launch-promax-20260921","cooldown_until":null}}
        """
    let response = try JSONDecoder().decode(ClaudeQuotaProvider.ClaudeUsageResponse.self, from: Data(json.utf8))
    let now = try #require(QuotaHelpers.parseRFC3339UTC("2026-10-04T12:00:00Z"))
    let report = ClaudeQuotaProvider.mapUsage(response, subscriptionType: "max", now: now)
    let note = try #require(report.notes.first { $0.label == QuotaHelpers.rateLimitResetsLabel })
    #expect(note.value == "2 available")
    #expect(note.expiresAt == QuotaHelpers.parseRFC3339UTC("2026-10-22T16:00:00Z"))
}

@Test func mapCodexNotesModelAvailability() throws {
    let json = """
        {"plan_type":"prolite","model_usage":{
          "gpt-6-astra":{"available":true,"available_at":null,"credits_would_enable":false},
          "gpt-6-nova":{"available":false,"available_at":"2026-10-22T16:00:00Z","credits_would_enable":true},
          "gpt-6-zeta":{"available":false,"available_at":null,"credits_would_enable":false}}}
        """
    let response = try JSONDecoder().decode(CodexQuotaProvider.ChatGptUsageResponse.self, from: Data(json.utf8))
    let report = CodexQuotaProvider.mapUsage(response)
    #expect(report.notes.isEmpty == true)
    let notes = report.additionalModelNotes
    #expect(notes.contains(QuotaNote(label: "Additional models", value: "gpt-6-astra")))
    let models = notes.filter { $0.label.hasPrefix("gpt-") }
    #expect(models == [
        QuotaNote(label: "gpt-6-nova", value: "unavailable until 2026-10-22, credits would unlock it"),
        QuotaNote(label: "gpt-6-zeta", value: "unavailable")
    ])
}

@Test func additionalModelNotesFollowDisplayPreference() {
    let regular = QuotaNote(label: "Spend limit", value: "100")
    let model = QuotaNote(label: "Additional models", value: "gpt-6-astra")
    var quota = SubscriptionQuotaReport.forProvider("Codex")
    quota.notes = [regular]
    quota.additionalModelNotes = [model]
    var prefs = ProviderPreferences()

    #expect(prefs.showAdditionalModelUsage == false)
    #expect(prefs.visibleNotes(quota: quota) == [regular])

    prefs.showAdditionalModelUsage = true
    #expect(prefs.visibleNotes(quota: quota) == [regular, model])
}

@Test func cloudSessionCreditIsConvertedWithoutVATDeduction() {
    let credit = DollarUsage(usedCents: 0, limitCents: 25000, remainingCents: 25000, usedPercent: 0)
    let pricing = DisplayPriceOptions(currency: .eur, vatRatePercent: 19, automaticallyDeductVAT: true)
    let net = ReportLabels.dollarUsageLabel(credit, pricing: pricing.withoutVATDeduction)
    #expect(net == "€0.00/€\(String(format: "%.2f", 250 * Pricing.usdToEUR)) (0% used)")
    #expect(pricing.withoutVATDeduction.currency == .eur)
    #expect(pricing.automaticallyDeductVAT == true)
}

@Test func copilotFreeTierGroupsShowBareCounts() {
    let chat = QuotaWindow(label: CopilotQuotaLabels.chatWindowLabel, usedPercent: 9, resetsAt: nil, entitlement: 200, remaining: 182, percentRemaining: 91)
    let items = CopilotQuotaLabels.displayItems(chat)
    #expect(items == [QuotaNote(label: "Entitlement", value: "200"), QuotaNote(label: "Usage", value: "18")])
}
