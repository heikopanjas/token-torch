# Recent Updates & Decisions

This file is the append-only log of project decisions and notable changes, maintained by coding agents following the `recent-updates` skill. Everything below the marker line is user-owned history: slopctl never overwrites it during init or merge.

<!-- {changelog} -->

### 2027-01-01 11:45 (v5.15.0, fable-only resets and codex object fields)

- claude's `Rate limit resets` row marks resets that refill only what fable used, e.g. `3 available (Fable only)` or `2 available (1 Fable only)`; it reads `gives_back_weekly`, the flag claude code uses, because `type` is `full` for both kinds
- rationale: the live capture showed three fable resets that the row presented as if they cleared the whole weekly limit (user decision)
- codex `spend_control.individual_limit` is an object on business and enterprise seats, but was decoded as a number, which failed the whole codex section; it is now a `Spend limit` window with percent, reset date, bar and usage alerts instead of a note
- codex `rate_limit_reached_type` is also an object in openai's client, but was decoded as text, which would fail the section for any plan once a limit is reached; both shapes are now accepted and the known kinds have readable labels
- the codex shapes come from openai's codex client and a published business response; they were not seen on a live account here
- no version bump: 5.15.0 is not tagged yet

### 2027-01-01 11:30 (v5.15.0, codex reset expiry and new api capture)

- the codex `Rate limit resets` row now shows when the next reset expires, like claude's; the date comes from `GET /wham/rate-limit-reset-credits`, requested only while the usage response reports available resets
- the request is optional (10 second timeout through the new `timeout` parameter of `HTTPClient.getJSON`); a failure or a differing count leaves the row without a caption, and the `/consume` endpoint is never called
- not confirmed live: the account had 0 codex resets on 2027-01-01, so the response shape comes from openai's own codex client and its tests
- `UsageResponseCapture` records several urls per provider and writes `codex-reset-credits-response.json` when that list was requested
- `docs/unused-usage-response-fields.md` has a 2027-01-01 section: claude added precise percentages, `limits[].scope_key`, `meter` and reset grant details; codex is unchanged; copilot only flipped two feature flags
- rationale: codex resets can lapse unnoticed, and the count alone gives no hint (user decision: reset expiry and recording the capture, no usage pace feature)
- version bump: 5.14.7 to 5.15.0 (MINOR - new feature)

### 2027-01-01 (v5.14.7, anthropic org costs no longer fail on the first of the month)

- on 2027-01-01 `cost_report` answered 400 "ending date must be later than starting date" for 2027-01-01 to 2027-02-01: the api cuts a future `ending_at` back to the start of the current utc day, so a period that starts today is empty
- `AnthropicOrgProvider.fetchOrgReport` now returns without a request until `DateRange.hasCompletedDay(since:now:)` is true, and sets `OrgUsageReport.isAwaitingFirstDay`
- the menu then shows "Costs appear after the first UTC day ends." instead of "No billed costs in this period.", because costs may exist but are not reported yet
- rationale: no date range can return the current day from this endpoint, so a request on the first day can only fail; openai requests are unchanged
- version bump: 5.14.6 to 5.14.7 (PATCH - bug fix; 5.14.6 is already tagged)

### 2026-12-13 15:00 (v5.14.6, vat deduction only for eur)

- `DisplayCurrency.allowsVATDeduction` is true only for eur; `DisplayPriceOptions.amountForDisplay` checks it, so no usd amount (plan prices, credits, org costs, spend) has vat deducted anywhere in the app
- the general tab disables the automatically deduct vat checkbox and shows it off while usd is selected; the stored preference is kept and returns when eur is selected
- rationale: us prices exclude sales tax, so deducting vat from a usd amount understated it and the enabled checkbox suggested otherwise (user request)
- no version bump: 5.14.6 is not tagged yet

### 2026-12-13 (v5.14.6, anthropic org costs from cost_report, vendor euro plan prices)

- price check on 2026-12-13: claude, chatgpt/codex and copilot plan prices are unchanged; cursor was renamed grok build on 2026-11-30 with new plans, but its plan name and price come from its api, so nothing changes there (user decision: leave cursor as is)
- anthropic org costs now come from the admin api `cost_report` (billed usd per model, cents) instead of token counts times a hard-coded price table; the table predated the 5.x models (opus 5.5 $4/$20, sonnet 5.x $2/$10, haiku 5.5, fable and mythos, new cache multipliers, 1h cache writes at 2x) and overstated or understated every 5.x model
- removed the `usage_report` call, `Pricing.modelPricing`, the unused fallback map and the dead `AnthropicPricing` fetch; token counts were never shown in the menu; both org providers now say "no billed costs in this period" when empty
- rationale: billed costs stay correct through future price changes with no code update (user decision); the legacy `cost_report` was chosen over the beta analytics endpoint because it needs no beta header and fits the existing paging
- plan prices in eur now use the vendors' own euro list prices from the german pricing pages, vat included: claude pro €21.42, max €107.10, ultra €214.20; chatgpt go €8, plus €23, pro 100 €103, pro 200 €229, pro 500 €510; copilot and cursor keep the converted usd price
- usd list prices are no longer vat-deducted, because us prices exclude tax; before, ultra showed €170.92 (a converted $200) and €143.63 with 19% deduction instead of €214.20 and €180
- rationale: the user's claude ultra plan read €170.92 while claude.com showed €214; vendor euro prices are set separately, not converted (user decision: official eur prices)
- version bump: 5.14.5 to 5.14.6 (PATCH - corrects wrong cost and price figures)

### 2026-12-05 22:10 (v5.14.5, copilot rows group by quota)

- a captioned window row adds `rowSpacing` below itself, so on copilot free the gap sat between `Chat (monthly)` and its own `Entitlement` row, while `Usage` touched the next window row
- `MenuBuilder.appendCopilotGroup` now draws the window row with `groupedWithNext`, which drops that spacing, and puts `UsageMenuItemViews.groupSpacer()` with the same height before every group but the first
- rationale: each window row and its unit rows should read as one group (user request)
- no version bump: 5.14.5 is not tagged yet

### 2026-12-05 (v5.14.5, copilot free no longer shows a full monthly window)

- the free plan sends `premium_interactions` with `entitlement` 0, `remaining` 0 and `percent_remaining` 0.0; `snapshotUsedPercent` only skipped empty buckets without a percentage, so the menu showed `Monthly window` at 100% used with a dark red bar and the usage alert could fire
- `snapshotUsedPercent` now skips every bucket with a zero entitlement, because a share of a zero cap means nothing; the zero entitlement is used instead of `has_quota` so empty buckets without that flag are caught too
- `Extra usage`, `Extra usage limit` and `Extra usage used` show only under the monthly window; free reports `overage_permitted: false` on chat and completions, which repeated `disabled` under each group (user decision: hide extra usage on free)
- removed the old free-tier path (`monthly_quotas`, `limited_user_quotas`, `limited_user_reset_date`, `CopilotQuotaBuckets`, `mapFreeTier`); a live free account now sends chat and completions as capped `quota_snapshots` buckets, so the fallback no longer runs (user decision)
- `mapCopilotFreeTierFromLiveShape` replaces the old-format free test with the captured response shape
- rationale: the downgrade to free showed a false limit warning and three identical extra usage rows
- version bump: 5.14.4 to 5.14.5 (PATCH - display bug fix)

### 2026-11-19 19:29 (v5.14.4, extra usage rows match across providers)

- codex now lists `Extra usage` before `Rate limit resets`, as claude already did; the codex balance became a note from `CodexQuotaProvider.extraUsageNote` instead of a credits row, because the menu draws the credits row after every note
- codex reads `disabled` when `has_credits` is false; the api has no on/off flag, so a zero balance also reads as disabled (user decision)
- claude shows `disabled` instead of `turned off by you`; `extra_usage.user_disabled` is no longer decoded
- copilot `Overage`, `Overage limit` and `Overage used` are now `Extra usage`, `Extra usage limit` and `Extra usage used`; all three providers share `QuotaHelpers.extraUsageLabel`
- removed the codex-only credits path that became unused: `ReportLabels.codexCreditsLabel`, `CreditsInfo.balanceCredits` and `CreditsInfo.creditUnitsCurrency`
- rationale: the same concept should read the same way, in the same place, for every provider
- version bump: 5.14.3 to 5.14.4 (PATCH - display wording and order; 5.14.3 is already tagged)

### 2026-11-09 22:45 (v5.14.3, tests no longer leave plists in ~/Library/Preferences)

- the five tests that build a `UserDefaults` suite (import source store, repair log, usage alert state) now get it from `TemporaryUserDefaults.make()`; each suite is a plist under `$TMPDIR/token-torchTests.UserDefaults`, which the first use in a run clears
- the `removePersistentDomain` defers are gone: they left an empty `tokentorch.tests.*.plist` in `~/Library/Preferences` for every run, and about 260 had piled up
- rationale: a plain-named suite cannot be cleaned up from a test, because `cfprefsd` writes a deleted plist back; a suite named by an absolute path is stored at that path
- `TemporaryUserDefaults.swift` is a new test file, added to `project.pbxproj` by hand because the test group is not folder-synced
- no version bump: tests only, no app behavior change

### 2026-11-09 11:16 (v5.14.3, copilot pro no longer shows as free)

- `PlanBranding.copilot` and `copilotPrice` mapped `copilot_plan` `individual` to free and read the sku only to detect `free_limited_copilot`; a copilot pro account returns `individual` + `monthly_subscriber_quota` (seen in the app log), so it showed free with no price
- a private resolver shared by name and price now reads `access_type_sku` for `individual`: monthly and yearly subscriber skus are pro, the `plus_` skus are pro+, the `max_` sku is max, `free_educational_quota` is student
- `individual` with a missing or unknown sku shows `Individual` with no price instead of claiming free
- `individual_pro` moves from pro to pro+; this rests on third-party projects (onwatch, tinybar), not on an account seen here, and the user accepted that in the plan
- the plan is never inferred from `entitlement`: this pro account has 1500 credits, the figure at least one third-party tool reads as pro+
- rationale: the credits were right and only the plan name was wrong, because `individual` does not distinguish free from pro
- version bump: 5.14.2 to 5.14.3 (PATCH - bug fix; 5.14.2 is already tagged and on main)

### 2026-11-09 10:27 (v5.14.2, codex model rows follow the additional model usage switch)

- the codex `model_usage` rows (`Additional models`, such as gpt-6-astra, and unavailable models) now show only when **Show additional model usage** is on; they used to be plain notes, which the menu always prints, so the switch only controlled `additional_rate_limits` windows such as codex spark
- the rows moved to `SubscriptionQuotaReport.additionalModelNotes`, and `ProviderPreferences.visibleNotes(quota:)` selects them at display time, so toggling does not refetch
- the rows are hidden by default because the switch defaults to off; with the switch on they follow any `promo` notes
- rationale: the switch should control all per-model information for codex, as the user expected
- version bump: none beyond 5.14.2 (same unreleased patch)

### 2026-11-09 10:19 (v5.14.2, claude repair log is off by default)

- `ClaudeRepairLog` now writes nothing unless the `tokentorch.claudeRepairLogEnabled` default is true, in every build configuration
- turn it on with `defaults write com.panjas.tokentorch tokentorch.claudeRepairLogEnabled -bool true`, or for one launch with the arguments `-tokentorch.claudeRepairLogEnabled YES`; there is no settings control
- while the log is off, `claude` runs without `--debug-file`, and the repair diagnostics show `repair log: off` with the enable command instead of a path to a file that does not exist
- rationale: the user confirmed the repair fix works and does not want a diagnostics file in normal operation; a hidden default still reaches an app started from finder or at login, which an environment variable would not
- this replaces the 2026-11-08 decision to log every repair attempt; a replacement refresh trigger still needs log data from real failures, collected with the log turned on
- version bump: none beyond 5.14.2 (same unreleased patch)

### 2026-11-08 13:53 (v5.14.2, claude repair finds the cli outside launchd path)

- claude repair from the installed release app failed with `claude executable: <not found>`: an app started from finder or at login gets launchd's minimal `PATH` (`/usr/bin:/bin:/usr/sbin:/sbin`), and claude code's native installer puts `claude` in `~/.local/bin`; xcode and terminal launches inherit the shell `PATH`, which hid the bug
- the lookup now searches `PATH`, then `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin` and `/usr/local/bin`; an explicit claude cli path in settings still wins
- when no executable is found, repair fails at once instead of polling the vendor session for 45 s, and logs `claude not found` with the diagnostics
- the repair failure message no longer ends a wrapped error with a double period
- rationale: repair must work for the default install without asking the user to set the cli path by hand
- version bump: none beyond 5.14.2 (same unreleased patch)

### 2026-11-08 04:35 (v5.14.2, claude repair unsets the config dir and logs each attempt)

- correction to the 03:35 entry: an empty `CLAUDE_CONFIG_DIR` is not the same as unset; only the keychain lookup reads it with `||`; other claude code paths use `??`, so the empty value put settings, skills and agents relative to the repair working directory (seen in the 2.1.311 debug log: `user=skills`, `/private/tmp/settings.json`)
- the repair shell now unsets `CLAUDE_CONFIG_DIR` for the default profile and exports it only for a non-empty path; the suggested manual command for the default profile is `env -u CLAUDE_CONFIG_DIR ANTHROPIC_API_KEY="" claude -p "/usage"`
- found why repair still failed with the right keychain item: since 2.1.311, `claude -p "/usage"` answers from the cached usage snapshot (`cachedUsageUtilization`, up to 60 s old) and logs "endpoint not asked"; without a request, claude code never runs its token refresh (5 minutes before expiry, or forced after a 401)
- added `ClaudeRepairLog`: every repair attempt goes to `~/Library/Logs/Token Torch/claude-repair.log` (mode 0600, rotated once at 1 MB, release builds too) with the trigger, session fingerprints and expiry, diagnostics, exit and duration, redacted terminal output, claude code's `--debug-file` output, and the poll result
- rationale: the user chose to collect real failure logs before picking a replacement refresh trigger; this overrides the earlier rule that repair output is never logged; token values still never appear
- version bump: none beyond 5.14.2 (same unreleased patch)

### 2026-11-08 03:35 (v5.14.2, claude repair for the default profile)

- claude repair now passes an empty `CLAUDE_CONFIG_DIR` when the imported credential is the default `Claude Code-credentials` keychain item; it used to pass `~/.claude`
- claude code (verified in the 2.1.311 binary) adds `-<sha256(path) prefix 8>` to its keychain service whenever `CLAUDE_CONFIG_DIR` is non-empty, even for `~/.claude`; so repair looked for `Claude Code-credentials-b7aa6628`, found no login, and never refreshed the default item; an empty value counts as unset because claude code reads the variable with `||`
- custom and hashed sources keep their directory path; with no known source, repair still prefers an existing `~/.config/claude`, else uses the default profile
- repair now passes the `CLAUDE_CONFIG_DIR` value as a string instead of a url; the failure message's suggested command and the diagnostics follow it (diagnostics print `default (CLAUDE_CONFIG_DIR empty)`)
- found after moving the claude config dir from `~/.config/claude` back to `~/.claude`: the 2026-08-05 fix only covered custom directories, and the default case broke as soon as repair started setting the variable
- rationale: repair must target the keychain item the user's own `claude` writes to
- version bump: 5.14.1 to 5.14.2 (PATCH - bug fix, no new feature)

### 2026-10-31 16:45 (v5.14.1, api credit check and admin key names)

- checked whether anthropic reports the claude ultra monthly api credit or the console prepaid balance; neither does: `/api/oauth/usage` has no credit field (`spend.balance` null, new `promo_credits` null); the admin api has no balance or credit endpoint (`credits`, `balance`, `billing` return 404, not in the docs), and `cost_report` lists only costs
- `docs/unused-usage-response-fields.md` gets a 2026-10-31 section with the new claude fields (`promo_credits`, `granite_teacup`, `starry_waterfall`, `amber_cistern_offer`, `pace`, `cedar_ember.paused_held`, `weekly_scoped_shares`); codex and copilot have no new fields; the sample json files keep the 2026-10-04 capture
- corrected the admin key keychain names in `AGENTS.md`: `com.tokentorch.keys.claude.adminKey` and `com.tokentorch.keys.codex.adminKey`, not `anthropic` / `openai`; the service is built from the `ProviderID` raw value
- rationale: record that the credit can't be shown yet, and fix wrong names that broke a manual keychain lookup
- no version bump: documentation only

### 2026-10-31 15:45 (v5.14.1, claude max and ultra plan names)

- anthropic renamed its individual plans on 2026-10-30: max 5x is now max ($100/mo) and max 20x is now ultra ($200/mo); prices are unchanged and subscribers were migrated automatically; verified ultra accounts have no 5-hour limit, the weekly limit stays
- `PlanBranding.claude` / `claudePrice` now show max and ultra instead of the multiplier names; one private resolver maps `ultra`, or `max` with a tier containing `ultra` or `20x`, to ultra and every other `max` to max, so name and price can't diverge; `max` without a recognized tier keeps no price
- no code change for the missing 5-hour window: a null `five_hour` already produces no row, now covered by a test
- max and ultra include monthly api credits ($100 / $200), but no usage endpoint reports them, so they are not shown
- openai: no price or plan name change; on 2026-10-29 it cancelled the planned pro 200 cut and doubled work and codex allowances for pro 100/200/500 and business premium; token torch reads percentages from `/wham/usage`, so nothing changes for codex
- sources: claude.com/pricing, the claude x announcement as reported by datastudios.org, openusage commit `dd94b65` (issue #1497), kingy.ai and morphllm.com for the openai changes
- rationale: show the plan names subscribers now see in their accounts
- version bump: 5.14.0 to 5.14.1 (PATCH - corrected plan labels, no new feature)

### 2026-10-27 12:57 (v5.14.0, notarization profile panjas-notarize)

- local `./build.sh --release --notarize` now defaults to the keychain profile `Panjas-Notarize` instead of `developer-id-notary`; it is a general profile backed by an app store connect api key; `NOTARIZE_PROFILE` still overrides it
- updated the default in `build.sh` and the profile name in `AGENTS.md` and `README.md`
- ci is unchanged: `release.yml` passes the api key from secrets to `notarytool` and uses no keychain profile
- verified: `notarytool history --keychain-profile Panjas-Notarize` succeeds locally
- rationale, by user decision: one general notarization profile for all apps
- no version bump: build tooling only

### 2026-10-25 21:45 (v5.14.0, sparkle automatic updates)

- release builds update themselves with sparkle 2 (spm, `upToNextMajorVersion` from 2.10.0, pinned to 2.10.0; 2.10.1 was published the same day and skipped): one `AppUpdater` owns the `SPUStandardUpdaterController`; the updater starts only in release builds outside the unit-test host (`AppEnvironment`)
- scheduled checks use sparkle's gentle reminders, because the app has no dock icon: an update not shown in immediate focus is announced with an `updateAvailable` notification, and clicking it brings sparkle's window to the front; the app switches to `.regular` while sparkle shows a window
- signed updates only: `SUPublicEDKey`, `SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction` in info.plist, guarded by a unit test; the key is in the login keychain under `com.panjas.tokentorch`, and the private key is the `SPARKLE_ED_PRIVATE_KEY` secret
- the release workflow packages an app-only update archive, validates the build number against the live appcast, generates and validates the signed appcast, publishes archives to the `sparkle-updates` prerelease, and deploys only `appcast.xml` to github pages in a separate job after the archive exists
- both workflows now use `github.run_id` as `CFBundleVersion`; `GITHUB_RUN_NUMBER` counts per workflow, so a prerelease could outrank the next release and never be updated
- every `xcodebuild` call passes `-clonedSourcePackagesDirPath .build/SourcePackages` so sparkle's tools have a fixed path; the bom lists the `Package.resolved` pins; the release changelog starts at the previous `v*` tag
- **About…** stays in the status menu and the app menu but opens settings on the **Info** tab, which now shows the app icon, version and build, copyright, **Check for Updates…**, and sparkle's automatic check and download toggles; the standard about panel and its window tracking are gone; there is no update menu item
- removed the info tab's vendor credential source list and its code (`VendorCredentialSourceInfo`, `vendorCredentialSourceInfo()`, keychain metadata types); `VendorCredentialImportSourceStore` stays because claude repair uses it, and keychain account discovery now uses `KeychainReader.genericPasswordAccounts(service:)`
- fixed `AppActions.settingsWindow` being nil after settings was closed once, which would have let an ending update session hide a reopened settings window
- verified locally end to end: a 5.14.0 build 100 updated itself to build 200 from a locally served, signed appcast
- rationale, by user decision: automatic updates instead of manual downloads; the about details and update controls live in one place; the vendor source list was a debugging aid that is no longer needed
- version bump: 5.13.0 to 5.14.0 (MINOR - new automatic update feature; the removed source list was a diagnostic display that no workflow depended on, so it is not treated as a breaking change); 5.14.0 is the first sparkle release, so earlier versions need one manual install

### 2026-10-25 18:30 (v5.13.0, correction: 5.13.0 was already released)

- correction: v5.13.0 was released on 2026-10-08 (pr #15), so today's entries that say "lands in the unreleased 5.13.0" are wrong; those changes (shared notarization profile, ci api key notarization, team id from export options, ad-hoc signed ci tests) were merged to main after the release
- the post-merge release run for pr #16 notarized successfully with the app store connect api key, then stopped at create github release because tag v5.13.0 already exists; no release was created or changed
- by user decision there is no new release: the merge changed only ci and build tooling, and a red release run after a merge without a version bump is expected
- rationale for the mistake: the version check used local tags that had not been fetched; run `git fetch --tags` before deciding whether a version is released

### 2026-10-25 18:00 (v5.13.0, ad-hoc signed ci unit tests)

- ci unit tests in both workflows run ad-hoc signed (`CODE_SIGN_IDENTITY=-`, empty `DEVELOPMENT_TEAM`, `ENABLE_HARDENED_RUNTIME=NO`) instead of with the developer id certificate; the test step no longer gets `APPLE_SIGNING_IDENTITY`
- hardened runtime is off for tests because library validation could reject the ad-hoc test bundle loaded into the test host
- rationale, by user decision: the suite needs no real signature (empty entitlements, in-memory keychain store), and keeping signing secrets to the archive step limits their exposure; same as senor-particle; verified locally with the same settings, all tests passed
- no version bump: ci only, lands in the unreleased 5.13.0

### 2026-10-25 17:45 (v5.13.0, team id from export options)

- both workflows now read the team id from the committed `exportOptions.plist` (`teamID`) in the read version step and pass it as `DEVELOPMENT_TEAM` to the test and archive builds; the `APPLE_TEAM_ID` secret is no longer used
- this supersedes the earlier note that `APPLE_TEAM_ID` stays for the archive step
- rationale: the team id is public (it is in every signature) and already committed in `exportOptions.plist`; same pattern as senor-particle, and it keeps one source for the team id
- no version bump: ci only, lands in the unreleased 5.13.0

### 2026-10-25 17:30 (v5.13.0, ci notarization with app store connect api key)

- `release.yml` notarizes with the app store connect api key from the `APPSTORE_CONNECT_KEY_ID`, `APPSTORE_CONNECT_ISSUER_ID`, and `APPSTORE_CONNECT_KEY_P8_BASE64` secrets instead of a `TokenTorch-Notarize` profile built from the apple id secrets
- the submit step fails unless notarytool exits 0 and reports `Accepted`, and prints the notarytool log for a failed submission; cleanup deletes the decoded `.p8`
- `APPLE_ID` and `APPLE_ID_PASSWORD` are no longer used and can be deleted from the repository secrets; `APPLE_TEAM_ID` stays because the archive step needs it
- rationale: same pattern as senor-particle and aranetkit; no app-specific password is stored, and failed submissions show apple's log in the run; a local token torch notarization with the same team key was accepted on 2026-10-25
- no version bump: ci only, lands in the unreleased 5.13.0

### 2026-10-25 (v5.13.0, shared notarization api key profile)

- local `./build.sh --release --notarize` now defaults to the keychain profile `developer-id-notary`, an app store connect api key shared by all developer id apps of the team, instead of the per-app apple id profile `TokenTorch-Notarize`
- `build.sh` setup hints now show the `--key` / `--key-id` / `--issuer` form; the now unused `TEAM_ID` variable was removed
- ci is unchanged and still notarizes with the apple id secrets
- rationale: one api key profile for every app avoids storing an app-specific password per app; the profile was verified with `notarytool history` and has been used for successful notarizations since 2026-10-22
- no version bump: build tooling only, lands in the unreleased 5.13.0

### 2026-10-04 15:32 (v5.13.0, copilot monthly window row)

- the copilot section now starts with a **Monthly window** row like the claude and codex windows: percent used, the monthly reset as a caption, and the usage bar; the detail rows below state amounts, with **Usage** now in credits (`667 credits`) instead of percent
- free-tier chat and completions groups are labeled **Chat (monthly)** and **Completions (monthly)** and keep plain counts
- dropped the **Quota period** line, since the reset caption already shows the end date and countdown; with no remaining reader, copilot no longer sets `billingCycleStart` / `billingCycleEnd`, and `monthlyQuotaPeriodStart` and `MenuFormat.quotaPeriodCaption` were removed
- `MenuBuilder` renders every non-cursor window through one `appendWindowRow`, and copilot only adds its unit rows; the bar-on-a-detail-row lookup (`percentUsedLabel`) and the group caption are gone
- the renamed window changes copilot's usage alert key, so a user already in the orange or red band may get one alert for the renamed row
- rationale, by user decision: line copilot up with the other two subscription sections
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 15:23 (v5.13.0, copilot overage used row)

- the copilot overage count row is now **Overage used** with a unit (`500 credits`), pairing with **Overage limit** `10000 credits`; it still appears only when `overage_count` is above 0
- the unit rule is unchanged: "credits" for the ai credits group, bare numbers for free-tier chat and completions
- rationale: after the copilot rows gained units, this was the only amount in the group without one
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 15:14 (v5.13.0, align copilot rows with claude and codex)

- copilot group rows now read **Entitlement** `20000 credits` (was Entitlement credits `20000`), **Usage** `3% used` (was Percent used `3.4%`), and **Overage limit** `10000 credits`; the **Used credits** row is gone
- the usage percent now uses the same whole-percent text as the claude and codex windows, via the new `QuotaHelpers.formattedPercentUsed`, which `MenuFormat.percentUsed` now also uses
- the "credits" unit applies only to the ai credits group (`CopilotQuotaLabels.aiCreditsLabel`); free-tier chat and completions groups count messages and completions, so they keep bare numbers
- rationale, by user decision: the three subscription sections should read the same way, with the amount and its unit on the right
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 15:07 (v5.13.0, codex extra usage as credits only)

- the codex extra usage row now shows only the credit count (`250 credits`) instead of a money value plus credits (`€7.18 · 250 credits`)
- removed the fixed $0.04 per-credit constant (`CodexQuotaProvider.creditUSDValue`); `ReportLabels.codexCreditsLabel` no longer takes pricing options
- rationale, by user decision: `/wham/usage` reports credits only, so the money value was our own estimate; the hard-coded rate could drift from openai's pricing, and automatic vat deduction treated credits as vat-inclusive charges, which may not hold for granted credits
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 14:58 (v5.13.0, codex pro plan names)

- codex plans now use openai's current price-based names: `prolite` shows as pro 100 (was pro lite), `pro` as pro 200 (was pro), and the newly recognized `promax` as pro 500 at $500/mo
- `self_serve_business_prolite` is recognized as business premium, with no list price since business plans are per seat
- rationale: matches openusage commit aeceecc (2026-10-02), which verified the names against openai's published plan names and the chatgpt desktop app; the old names no longer match what openai calls the plans
- the $500/mo price for pro 500 follows from the price-based naming; openai's pricing page was not checked directly
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 14:39 (v5.13.0, claude reset expiry as caption)

- the claude rate limit resets row now reads `1 available`, with the next grant's expiry as a caption underneath (`expires 2026-10-22 16:00 UTC · in 17d …`), matching the cloud session credit row
- `QuotaNote` gained an optional typed `expiresAt` date that the menu formats with `MenuFormat.expiryCaption`, instead of the date being baked into the value text
- rationale: one caption style for "this runs out on …", and the value stays short enough not to compete with the count
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 14:31 (v5.13.0, codex usable-now resets only when positive)

- the codex rate limit resets row appends "N usable now" only when `applicable_available_count` is above 0, so it now reads `3 available` instead of `3 available, 0 usable now`
- meaning per third-party reverse engineering (teamclaude pr #430, openusage's `nothing_to_reset` redeem code): the count of held credits that would reset a window right now, 0 whenever no window has usage to clear
- rationale: "0 usable now" read as if the credits were blocked, when it only meant no reset was needed
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 14:25 (v5.13.0, remove claude 7-day usage by surface row)

- removed the claude **7-day usage by surface** note and the `seven_day_breakdown` decoding, by user decision: the split across claude code, chats and cowork doesn't help judge how much limit is left
- the field is listed in `docs/unused-usage-response-fields.md` for future reference
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 14:17 (v5.13.0, codex additional models row)

- codex `model_usage` entries with `available: true` are now shown in one **Additional models** row (e.g. `gpt-6-astra`); unavailable entries keep their own row with the future availability date from `available_at`
- labeled "additional" rather than "available" by user decision: the block lists only gated models outside the regular lineup, so "available models" would suggest that unlisted models such as sol, terra and luna are unavailable
- not labeled "unlimited": a null `available_at` only means no future availability date applies, and a third-party team sample showed the model still `available: true` at a 100% 5-hour limit with credits, so usage still counts against the normal windows
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 13:53 (v5.13.0, drop row captions, exempt cloud credit from vat)

- removed the caption under claude's rate limit resets row and under codex's extra usage row, by user decision: only the reset count matters, not which promotion granted it, and the message estimate was noise; grant `label` / `clears` and `approx_*_messages` are no longer decoded and are listed in `docs/unused-usage-response-fields.md` instead
- `QuotaNote.caption` and `CreditsInfo.caption` were removed with them, since nothing else used them
- window dollar amounts (the cloud session credit) now format with the new `DisplayPriceOptions.withoutVATDeduction`, so a $250 credit shows as about 213.65 eur instead of 179.54 eur with 19% automatic deduction
- rationale: automatic vat deduction treats amounts as vendor gross prices; a promotional credit is granted, not charged, so deducting vat understated it
- found by running the app and checking the menu, where the reset caption was also truncated
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 13:37 (v5.13.0, surface more usage fields and record the unused ones)

- claude: a **7-day usage by surface** note from `seven_day_breakdown` (e.g. claude code 97% · chats 3%), an extra usage note that distinguishes a user opt-out and a reached spend limit, and a caption on the rate limit resets note naming the next grant and the windows it clears
- codex: the credits row gets a caption estimating what the balance buys from `approx_local_messages` / `approx_cloud_messages`, and each model reported as unavailable in `model_usage` gets a note with its unlock date when known
- `QuotaNote` and `CreditsInfo` gained an optional `caption` rendered under the menu row, and note dates share `QuotaHelpers.formattedNoteDate`
- new `docs/unused-usage-response-fields.md` lists every field the live responses carry that the app still does not read, under a dated capture section (2026-10-04 11:03 utc), so future changes can start from it; new captures add sections instead of editing old ones
- the approx message arrays decode as `[Double]` and `available_at` as `JSONValue`, because a type mismatch in a decoded field would fail the whole codex response
- rationale: these were the fields from the live capture that add information without new requests; the rest are identifiers, feature flags, or unclear, and are kept as reference rather than shown
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 13:05 (v5.13.0, live capture confirms claude user agent and reset grants)

- a live capture with the new `claude-cli/2.1.280 (external, cli)` agent succeeded without a 429, and `cedar_ember` came back `eligible: true` with the opus 5.5 launch grant (1 reset left, ends 2026-10-22), confirming the query parameter and agent are both needed and working
- codex responses carry no `x-codex-*` headers, so openusage's header fallbacks for used percent and credit balance are not adopted
- `docs/` now holds the refreshed captures plus `*.headers.json`, with identifiers scrubbed, including header-borne ones (anthropic organization and workspace ids, request ids, cf-ray, etag, signed report-to url)
- rationale: record the live evidence behind the user agent change and the decision not to read codex headers
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 13:00 (v5.13.0, close usage response gaps found against openusage)

- claude usage is now requested with `?cedar_ember=1` and a claude code style user agent (`claude-cli/2.1.280 (external, cli)`), so one-off rate-limit reset grants are returned and counted into a **Rate limit resets** note with the next expiry
- the `iguana_necktie` window is identified as the claude code cloud sessions launch credit ($250 on max, expiring 2026-11-04 23:59 pt, which matches its `resets_at` exactly) and shown as **Cloud session credit** with dollar amounts, a usage bar, and an expiry caption instead of a codename row at 0%
- claude windows decode `limit_dollars` / `used_dollars` generically into a new `QuotaWindow.dollarUsage`, rendered by `ReportLabels.dollarUsageLabel`, which was extracted from cursor's credits label so both share one formatter
- codex reset credits show `applicable_available_count` alongside the total (`3 available, 0 usable now`); its meaning is undocumented, so both counts are shown by user decision; claude and codex now build this note through one helper, `QuotaHelpers.rateLimitResetsNote`
- copilot shows **Overage limit** from `overage_entitlement` while overage is enabled, and org-managed seats with zero-entitlement placeholders show **AI Credits used** from `credits_used` instead of an unavailable message
- the usage capture also records response headers to `*.headers.json`, always dropping `Set-Cookie`, so openusage's `x-codex-*` header fallbacks can be checked against real data before deciding to adopt them
- the captured `docs/` reference files now hold live responses with identifiers replaced by placeholders
- rationale: comparing live captures with openusage showed fields the app was dropping or mislabeling; the cloud credit row is user-visible money that previously read as a meaningless codename
- user agent risk: the earlier 429s came from a missing claude code agent; `claude-cli/*` is claude code's own format and is what openusage sends, so it is expected to stay in the claude code bucket
- no version bump: lands in the unreleased 5.13.0

### 2026-10-04 11:45 (v5.13.0, capture live usage responses from the command line)

- launching the app binary with `--capture-usage-responses <directory>` fetches claude code, codex, and copilot usage, writes each raw response body to the `docs/` reference file names in that directory, and exits without starting the menu bar ui
- the capture goes through the new `UsageOrchestrator.fetchSubscription(provider:interactive:)` with the existing non-interactive path, so credential import, auth recovery, and claude automatic repair behave exactly like a timer refresh
- raw bodies come from an `HTTPClient.responseRecorder` task-local filtered to each provider's `usageURL` (now a shared constant instead of a literal in the fetch), so no endpoint, header, or credential logic is duplicated, and normal fetches pay only a nil check
- output is re-indented by the new `JSONPrettyPrinter`, which rewrites whitespace only; `JSONSerialization` was rejected because it reorders keys and rewrites `2.0` as `2`, which would misdocument the wire format
- by user decision, the output is not redacted: it contains real account identifiers and must be scrubbed by hand before committing to `docs/`; errors still pass through `Redaction.redactSecrets()`
- rationale: the reference files in `docs/` could otherwise only be assembled from test fixtures, and the usage apis are undocumented and change without notice
- version bump: 5.12.0 to 5.13.0 (MINOR - new command line option, backward compatible)

### 2026-10-04 11:10 (v5.12.0, reference usage responses in docs)

- added `docs/` with one reference response body per subscription usage endpoint: `claude-code-usage-response.json`, `codex-usage-response.json`, `copilot-usage-response.json`
- the claude file is the live `/api/oauth/usage` capture already locked by `decodeClaudeUsageLivePayloadSurfacesFableWindow`; the codex file is assembled from the full `/wham/usage` test fixtures; the copilot file combines every field `CopilotQuotaProvider` decodes with the extra wire fields (`quota_id`, `token_based_billing`) seen in OpenUsage's captured fixtures
- identifying values (user id, account id, email) are placeholders so no real account data is committed
- rationale: the usage APIs are undocumented, so one in-repo example per endpoint lets anyone see the full payload shape without live credentials or reading decoder structs
- no version bump: documentation only, no app behavior change

### 2026-09-03 15:15 (v5.12.0, notify when a usage limit runs high)

- a desktop notification now fires when a capped row's usage climbs into the orange or red bands (`ProviderPreferences.usageAlertStartLevel`, Orange 75% or Red 87%, Settings → new Notifications tab), escalating once per higher band and re-arming if the row falls back to a lower one (e.g. a window reset)
- scope is exactly the rows the usage bar already attaches to: `CappedUsageRows` reuses `ProviderPreferences.visibleWindows` and the new `cappedUsedPercent`/`creditsRowPercent`/`cursorCreditsPercent` properties on `QuotaWindow`/`CreditsInfo`/`SubscriptionQuotaReport` in Core, so a row hidden by a display preference or a disabled provider never alerts, and a bar, its printed text, and an alert can never disagree
- `UsageAlertEvaluator` is a pure state machine persisted via `UsageAlertStateStore` (UserDefaults, `AppBrand.usageAlertStateKey`), keyed per row by a `UsageAlertRowKey` that disambiguates same-label duplicates (e.g. two Codex additional limits with no `limit_name`) and never encodes a percentage or reset time, so the key doesn't churn every window rotation
- `UsageLevel` moved from a plain enum to `String`-backed + `Comparable` so its band can be stored and ranked; its band edges now live once as `thresholdPercent`, feeding `level(forPercent:)`, the Settings popup titles, and the alert copy
- `MenuBarViewModel.evaluateUsageAlerts` runs and persists state on every refresh (interactive or not) so an escalation the user already saw isn't re-announced by the next timer tick, but only posts when the toggle is on, so enabling it mid-band doesn't burst a backlog
- rationale: the usage bar's color only helps while the menu is open; this surfaces the same signal without requiring the user to check
- the Notifications settings tab is new rather than an addition to the General tab, because `SettingsWindowController` sizes the settings window from `SettingsStyle.generalPaneHeight` at launch — growing that pane grows the window itself, which AGENTS.md's settings-window sizing rule forbids; a non-first tab has no such constraint
- extracted `ReportLabels.creditsPercent`/`cursorCreditsPercent` and their private `usedPercent` helpers, and `MenuBuilder.creditsPercent(for:credits:)` and its Cursor meter label literal, into the new Core properties above and `QuotaWindowLabel.cursorMeters`/`ProviderSection.heading`, so the alert scan and the menu read one definition instead of two
- version bump: 5.11.0 to 5.12.0 (MINOR - new user-facing feature, backward compatible)

### 2026-09-03 14:25 (v5.11.0, hide the usage bar below one percent)

- a row whose usage is under 1 percent now shows no bar at all rather than an empty track, and drops the bar band so it keeps its bar-less geometry
- the threshold lives in Core as UsageBarMetrics.minimumVisiblePercent with a showsBar helper, applied once in the row builder so every provider gets it without a repeated check
- rationale: a track with no perceptible fill reads as clutter on the untouched pools (fable, an unstarted codex window, spark), and the percentage is already stated in the row
- no version bump: refines the usage bar added in the unreleased 5.11.0

### 2026-09-03 13:55 (v5.11.0, usage indicator bar under capped rows)

- every menu row that states a percentage of a cap now carries a 2px bar: a full-width track with the used share filled, colored by band - under 50 light green, under 75 dark green, under 87 orange, under 95 light red, else dark red
- the rule is bar iff a cap percentage exists, so the claude and codex limit windows, cursor's three meters, copilot's percent used row, and the credits rows that print (x% used) get one, while codex's credit balance row, overage, and org billing cost rows do not
- the percent to color mapping and the clamped fill fraction live in Core as pure, unit-tested helpers; the fraction is clamped because copilot counts overage past 100 percent
- the five tones have no semantic system color equivalent, so each is a dynamic provider color pair and the bar draws in draw(_:) rather than a layer background, keeping the palette appearance-correct like the rest of the menu
- the bar sits in padding the row already reserved, so a captioned row grows 1pt, a caption-less row 5pt, and a row without a bar is laid out exactly as before
- a copilot group's percentage lives on the group window rather than its note rows, so the bar attaches to the row named by the new shared CopilotQuotaLabels.percentUsedLabel constant instead of a repeated literal
- credits bars reuse the same percent math the credits label text prints, so the bar and the printed percentage cannot disagree
- rationale: reading the menu meant parsing a number on every row to find the pool about to run out; length plus color makes that a glance
- version bump: 5.10.0 to 5.11.0 (MINOR - new user-facing display feature, backward compatible)

### 2026-09-03 (v5.10.0, fable row is opt-in on the claude tab)

- the Claude tab gained a **Show Fable usage** checkbox, default off, so the Fable share of 7-day limit row is now hidden unless the user asks for it
- the row is still fetched and mapped on every refresh; only the menu hides it, so toggling rebuilds the cached menu without a refetch, matching the codex spark and cursor value-row toggles
- the fable row keeps its position directly below the 7-day window rather than moving into additionalWindows, because a sub-cap listed after the other windows reads as an additive pool
- the label moved into a shared QuotaWindowLabel.claudeFableShare constant so the provider that produces the row, the menu that hides it, and the tests all match by construction instead of by repeated string literal
- the claude settings pane height is unchanged: the pane already had room below the admin key buttons for the checkbox and its hint
- settings panes now scroll: SettingsPaneViewController hosts each pane as the document of a scroll view, and panes build their content in makeContentView() instead of overriding loadView()
- a clipped pane opens scrolled to its top, and a pane shorter than the window still stretches to fill it, so every tab except claude looks and behaves exactly as before
- the settings window size is unchanged and must stay that way: it is a deliberate design decision, so a tab whose content does not fit scrolls rather than growing the window - noted as a rule in AGENTS.md
- rationale: the claude tab is 800pt inside a fixed 720pt window, so the bottom 160pt - the save/clear status row, and now the fable checkbox - was unreachable
- rationale: users who never run fable carried a permanent 0 percent row, and the project already had this exact opt-in pattern twice
- version bump: 5.9.0 to 5.10.0 (MINOR - new user-facing setting, backward compatible; prefs written before the flag decode with the row hidden)

### 2026-09-01 18:35 (v5.9.0, pin build.sh debug output path)

- build.sh now passes SYMROOT on the debug build and errors out if no app exists at the path it advertises
- rationale: xcode's global custom build-location preference overrides -derivedDataPath for products, so the script reported .build/Products/Debug while writing to Build/Products, and a two month old app sat at the advertised path and was launched instead of the new build
- a command line build setting outranks the xcode preference, which makes the output path deterministic on any machine
- bare xcodebuild test still honors the user preference since it produces nothing that ships
- no version bump: build tooling only, no shipped behavior change

### 2026-09-01 18:20 (v5.9.0, migrate historical log to updates.md)

- the full "Recent Updates & Decisions" history from 2025-11-11 through 2026-08-05 moved out of AGENTS.md into this file, verbatim and in its original order
- migrated entries keep the older `### date: Title` heading with **What** / **Why** / **How** paragraphs; entries written from here on use the `recent-updates` format
- AGENTS.md now ends after "Semantic Versioning" and carries instructions only, dropping it from about 111 KB to about 25 KB
- rationale: every session loaded roughly 930 lines of changelog as part of the primary instruction file, and the log already lived here
- no version bump: documentation only, no behavior change

### 2026-09-01 18:11 (v5.9.0, point agents.md at updates.md)

- the update protocol and documentation sections of AGENTS.md now send new log entries to UPDATES.md and reference the `recent-updates` skill instead of a log section inside AGENTS.md
- the swift coding conventions pointer moves from `.agents/skills/` to `.claude/skills/`, matching the agent tooling migration in 7c40e93
- rationale: AGENTS.md still described itself as the home of the changelog after the log moved to UPDATES.md, so the two files disagreed about where updates belong
- no version bump: documentation only, no behavior change

### 2026-09-01 (v5.9.0, claude fable weekly window)

- claude code menu now shows a Fable share of 7-day limit row directly below the 7-day window
- the row is named for a share rather than a window because weekly_scoped is a sub-cap inside the weekly limit, not a separate allowance, and two stacked percentages otherwise read as additive
- the plan-specific 50 percent figure is kept out of the label since fable runs on usage credits rather than the weekly limit on pro
- fable arrives only as a weekly_scoped entry of the /api/oauth/usage limits array, not as a top-level seven_day_* key, so the response decoder gained limits[] with its scope/model shape
- the row is pushed with skipIfEmpty false because an unstarted fable window reports percent 0 and a null reset, which the shared window helper would otherwise drop
- the limits array's session and weekly_all entries are ignored since they restate five_hour and seven_day
- the model is matched by case-insensitive substring on display_name or id, so a later versioned name such as Fable 5 does not silently drop the row
- rationale: fable usage was invisible in token torch; the field name was confirmed against a live read-only usage request rather than guessed from third-party docs, which disagreed
- version bump: 5.8.6 to 5.9.0 (MINOR - new user-facing quota row, backward compatible)

### 2026-08-05: Claude repair targets imported config + controlling terminal

**What**: Claude credential repair now sets `CLAUDE_CONFIG_DIR` from the imported credential source (hashed Keychain service / credentials file) and launches the repair shell through a self-exec PTY bootstrap that creates a real controlling terminal session. Failure diagnostics include secret-safe auth-selector states and the selected config directory.

**Why**: GUI LaunchServices environments often lack the user's shell `CLAUDE_CONFIG_DIR`, so repair was refreshing the default `~/.claude` profile while Token Torch polled a custom `~/.config/claude` Keychain namespace. `isatty` alone was also insufficient versus a session leader with `/dev/tty`.

**How**: `ClaudeCredentialPaths`, `ClaudeCredentialRepair`, `PseudoTerminalChildBootstrap`, `ProcessRunner` (`POSIX_SPAWN_SETSID`), tests, README, AGENTS. Version `5.8.6`.

### 2026-08-05: Claude repair via pseudo-terminal

**What**: Claude credential repair now launches `ANTHROPIC_API_KEY="" exec claude -p "/usage"` inside a pseudo-terminal so Claude Code sees a TTY on stdin/stdout/stderr. Also fixed the automatic-repair importer fall-through so opted-in background refreshes continue into repair instead of returning a needs-authorization notice.

**Why**: Pipe-backed subprocesses do not satisfy Claude Code's terminal requirement for subscription credential refresh; the verified scratch prototype refreshes only when run under `openpty`. The orchestrator branch previously inverted the automatic-repair continue helper.

**How**: `ProcessRunner.runInPseudoTerminal`, `ClaudeCredentialRepair`, `UsageOrchestrator.shouldReturnNeedsAuthorizationAfterImporterFailure`, tests, README, AGENTS. Version `5.8.5`.

### 2026-07-16: Route Codex windows by duration

**What**: Codex 5-hour and 7-day windows now use each `/wham/usage` window's `limit_window_seconds` instead of fixed primary/secondary slot labels. Core, code-review, additional/model, and reached-type displays share the duration-aware mapping; missing or unknown durations keep the positional fallback.

**Why**: Codex can temporarily place a sole weekly limit in `primary_window`, which made Token Torch label the weekly percentage and reset as the 5-hour window.

**How**: `CodexQuotaProvider`, regression tests, README. Version `5.8.2`.

### 2026-07-12: Unset Anthropic API key in Claude repair shell

**What**: Claude repair now launches a single `/bin/zsh` process that performs `unset ANTHROPIC_API_KEY` and then `exec`s the configured Claude executable with `-p "/usage"`. The original environment is passed to that shell, so the unset occurs literally in the process that becomes Claude.

**Why**: Removing the variable while constructing a direct child environment did not produce the expected Claude subscription-auth behavior. The refresh requires explicit same-shell unset semantics.

**How**: `ClaudeCredentialRepair`, focused process test, settings copy, README. Version `5.8.1`.

### 2026-07-12: Show Claude repair command output in menu errors

**What**: Failed Claude credential repairs now retain the redacted stdout/stderr from `claude -p "/usage"` in memory and append it to the menu error row. The existing copy control copies both the error and command output. Normal usage rows and desktop notifications receive only the repair error message.

**Why**: Users need the Claude CLI response to diagnose and share repair failures without Token Torch treating that response as a usage-data source.

**How**: `ClaudeCredentialRepair`, `TokenTorchError`, `ProviderReport`, `UsageOrchestrator`, `UsageMenuItemViews`, settings copy, tests, README. Version `5.8.0`.

### 2026-07-12: Refresh Claude credentials through usage command

**What**: Replaced the `claude doctor` repair touch with `claude -p "/usage"` for manual and opted-in automatic repairs. The child environment omits `ANTHROPIC_API_KEY` so Claude Code uses subscription OAuth and can refresh its vendor credential. Token Torch discards the command output and continues to obtain usage only through its existing provider API.

**Why**: User testing identified the usage command as a reliable way to make Claude Code rotate stale subscription credentials. Its output is not an app data source and must never affect Token Torch's usage display.

**How**: `ClaudeCredentialRepair`, Claude Settings copy, tests, README. Version `5.7.1`.

### 2026-07-12: Read vendor Keychain secrets through security CLI

**What**: Claude Code, Codex, and Cursor vendor Keychain fallback reads now use a shared timeout-bound `/usr/bin/security find-generic-password` path during startup/timer and interactive imports. Added an async process runner with cancellation, bounded concurrent output draining, and process cleanup. Security.framework remains responsible for Token Torch-owned secrets, metadata-only account discovery, writes, and deletes.

**Why**: Experimental branch testing aims to avoid vendor-item authorization dialogs caused by Token Torch's changing app identity by making Apple's `security` tool the requester. The CLI cannot suppress authorization UI, so dialog-free behavior is not guaranteed.

**How**: `ProcessRunner`, `SecurityCLIReader`, async vendor import/re-auth flow, shared Claude repair subprocess handling, tests, README. Version `5.7.0`.

### 2026-07-06: Fix About panel dock icon regression

**What**: Restored correct About-panel window discovery (new window diff, not pre-existing windows), retry delay while the panel appears, and `hasVisibleUserPanel` logic that only treats About as blocking while the lifecycle tracker is attached, so restore runs after dismiss even if the window is briefly still visible.

**Why**: An inverted `windowsBeforeShow.contains` check prevented attaching the lifecycle tracker, so closing About left Token Torch in `.regular` with a Dock icon.

**How**: `AppActions.swift`. Version `5.6.4`.

### 2026-07-06: Concurrency and conventions cleanup

**What**: Fixed concurrency warnings and correctness issues: `NotificationService.bootstrap()` uses async UserNotifications APIs; `HTTPClient.paginateCursor` no longer force-unwraps `URLComponents`; About-panel dismissal finishes unconditionally on `willCloseNotification`; GCD delays in `AppActions` and `UsageMenuItemViews` replaced with `Task { @MainActor }`. Applied Swift coding conventions (boolean `== true` / `== false` including `guard`, incremental `Self.`/`self.` in Settings) across the app target. DRY refactors: `QuotaHTTP.fetchSubscriptionQuota`, shared Claude credential paths/parser/JWT, `HTTPHeaders.bearerJSON`, `FlexibleDoubleDecoding`, generic org pagination, `OrgCostRow.fromUSD`/`fromEUR`, `SettingsLayout` secure-field/checkbox builders and keychain helpers, `SettingsPaneViewController` base class, `SettingsCopy`, MenuBar billing/percent/copy helpers; removed dead `secondaryCaption`.

**Why**: Swift 6 concurrency checks flagged nested `@Sendable` captures; duplicated provider/HTTP/credential code increased maintenance risk; project conventions require explicit boolean comparisons.

**How**: Core HTTP/credentials/providers, `AppActions`, `NotificationService`, MenuBar, Settings layout/copy, tests unchanged behavior. Version `5.6.3`.

### 2026-07-06: Restore accessory activation after About panel closes

**What**: Closing the standard About panel now restores `NSApplication` activation policy to `.accessory` so the Dock icon disappears again, matching Settings close behavior. `AppActions.restoreAccessoryActivationIfNeeded()` skips the restore while Settings or About remains visible.

**Why**: `showAbout()` switched to `.regular` for the panel but never switched back, leaving Token Torch in the Dock after dismissing About.

**How**: `AppActions.swift`, `SettingsWindowController` (`settingsWindow` tracking). Version `5.6.1`. Follow-up: locate the standard About panel by window diff/key window/class name (not English `About` title prefix), observe `willOrderOut` as well as `willClose`, and call `NSApplication.hide(nil)` before restoring `.accessory`. Version `5.6.2`.

### 2026-07-06: Claude doctor repair touch, readable error row, desktop notifications

**What**: Claude Code credential repair now runs `claude doctor` (with stdin newline to dismiss the exit prompt) instead of piping `/status` into a headless session, which did not trigger proactive OAuth refresh. Menu error rows size to the full wrapped message and include an SF Symbol copy-to-clipboard control. Added a general notification system: pure Core `AppNotification` factories, app-layer `NotificationService` (`bootstrap()` requests authorization on first launch and posts a welcome notification on grant; `post(_:)` is use-case agnostic). First consumer: edge-triggered desktop alert when background Claude repair fails, gated by new Claude Settings toggle **Notify me when background credential repair fails** (`ProviderPreferences.notifyOnRepairFailure`, default on; manual Refresh shows the menu only). Repair failures use `TokenTorchError.claudeRepairFailed` and `ProviderReport.error(..., isRepairFailure:)`.

**Why**: User testing confirmed `claude auth status` and piped `/status` do not refresh expired-but-refreshable tokens; `claude doctor` does (billing-free, trust dialog skipped). Long repair error text was truncated in the menu. Background timer failures need a visible alert when the menu is closed.

**How**: `ClaudeCredentialRepair`, `TokenTorchError`, `ProviderReport`, `UsageOrchestrator`, `UsageMenuItemViews` (`ErrorRowView`), `NotificationService`, `AppDelegate`, `MenuBarViewModel`, `ProviderPreferences`, Claude Settings UI, tests, README, AGENTS. Version `5.6.0`.

### 2026-07-03: Fix Codex credit unit display

**What**: Codex extra usage now treats `/wham/usage` `credits.balance` as remaining credit units instead of USD. The menu row is labeled **Extra usage** and displays the fixed USD equivalent at `$0.04` per credit alongside the whole credit count. Token Torch also surfaces `rate_limit_reset_credits.available_count` as a rate-limit reset note when the API reports available resets.

**Why**: A Codex credit balance of `250` was incorrectly shown as `$250.00`; public Codex/OpenUsage references describe the value as credits, equivalent to about `$10.00` at the fixed conversion rate.

**How**: `CodexQuotaProvider` stores `balanceCredits`, decodes `rate_limit_reset_credits`, `ReportLabels` formats Codex credits separately from monetary credit rows, `MenuBuilder` uses the Codex-specific **Extra usage** title, README documents the display, and tests cover credit mapping plus reset-count notes. Version `5.5.2`.

### 2026-07-03: Fix Claude automatic repair silent import fallback

**What**: Automatic Claude refreshes now try the normal no-prompt vendor importer before escalating to the Claude Code repair path. If that silent import cannot authorize and `ProviderPreferences.claudeAutomaticRepair` is enabled, the fetch falls through to repair instead of immediately showing a needs-authorization notice. Manual Claude refresh still bypasses the shared interactive importer and uses the delegated repair path directly.

**Why**: Background repair previously skipped the silent importer whenever the opt-in was enabled, which could force the heavier repair path and show "repair ran, but the Keychain access token did not change" even when the existing no-prompt import path should have refreshed Token Torch's copy.

**How**: `UsageOrchestrator` only self-imports Claude on manual refresh, adds a tested fall-through predicate for automatic importer authorization failures, and preserves the normal needs-authorization notice for providers without automatic repair. Version `5.5.1`.

### 2026-07-03: Invert Cursor value rows toggle to Show (hidden by default)

**What**: Replaced the Cursor Settings "Hide Total usage value and Bonus" checkbox with "Show Total usage value and Bonus" (`ProviderPreferences.showCursorUsageValueAndBonus`, default off). Cursor's `Total usage value` and `Bonus` menu rows are now hidden by default for all users until the box is ticked. Quota meters and Credits remain always visible.

**Why**: The value-framing rows are opaque, so they should be opt-in rather than shown by default. Hard flip (legacy `hideCursorUsageValueAndBonus` key ignored on decode) so every user starts hidden.

**How**: `ProviderPreferences` (rename + inverted default, decode new key only), `MenuBuilder` (`showCursorValueRows`/`showValueRows`, `if showValueRows`), Cursor Settings checkbox + `ProviderSettingsCopy` hint, README, tests. Version `5.5.0`.

### 2026-07-03: Claude auto-repair setting and configurable CLI path

**What**: Added two Claude Settings-tab options. An opt-in "Automatically repair credentials in the background" checkbox (`ProviderPreferences.claudeAutomaticRepair`, default off) lets the Claude Code credential repair run during automatic (startup/timer) refreshes, not just manual Refresh. A "Claude CLI path" field (`ProviderPreferences.claudeCLIPath`) lets the user point the repair touch step at the `claude` executable. Manual Refresh still always repairs on auth failure regardless of the checkbox.

**Why**: Repair previously only ran on manual Refresh, so expired Claude Code tokens were not fixed on the timer. Menu bar apps launched at login inherit a minimal PATH, so `claude` often was not found automatically; the explicit path setting fixes discovery.

**How**: `ProviderPreferences` (`claudeAutomaticRepair`, `claudeCLIPath`, backward-compatible decode); `ClaudeQuotaProvider.fetch(interactive:automaticRepairEnabled:claudeExecutablePath:)` routes through repair when interactive OR the setting is on; `UsageOrchestrator` threads preferences and skips the shared importer when Claude self-imports via repair; `ClaudeCredentialRepair.repairAndImport`/`touchClaudeCLIAuthPath`/`resolvedExecutable` accept an explicit path (valid explicit path wins, else PATH); `ProviderSettingsViewController` Claude block (checkbox + path field + Browse, blur-save), `ProviderSettingsCopy` hints, `SettingsStyle.claudePaneHeight`; tests for prefs decode/round-trip and executable resolution. Version `5.4.0`.

### 2026-07-02: Claude Code delegated repair

**What**: Added a Claude Code-only user-initiated repair path that avoids the shared interactive Keychain importer during manual Claude refresh. It can ask the `claude` CLI to touch its own auth path, poll no-prompt Claude sources for a changed Claude Code access token, read updated Claude Code OAuth JSON from credentials files or a timeout-bound `/usr/bin/security` command, and save a fresh Token Torch-owned copy.

**Why**: Claude Code may refresh or recreate its own Keychain item, which can invalidate Token Torch's prior Access Control permission and trigger repeated password prompts. Reading through the security CLI after explicit user action reduces prompts while preserving the rule that Token Torch never writes vendor-owned credentials or consumes Claude Code's refresh token.

**How**: `ClaudeCredentialRepair`, Claude-only `UsageOrchestrator` interactive bypass, `ClaudeQuotaProvider.fetch(interactive:)`, Claude Settings repair path, README, tests. Version `5.3.0`.

### 2026-07-02: Cursor value rows display toggle

**What**: Added a Cursor Settings checkbox to hide the Cursor menu's `Total usage value` and `Bonus` rows while leaving billing cycle, quota meters, and Credits visible.

**Why**: Cursor's value-framing fields are opaque and difficult for users to independently verify, so they should be optional display rows rather than unavoidable quota information.

**How**: `ProviderPreferences.hideCursorUsageValueAndBonus`, Cursor provider settings checkbox and hint, `MenuBuilder.appendCursorSubscription` display gate, README, tests. Version `5.2.0`.

### 2026-07-01: Settings Info tab for vendor credential metadata

**What**: Added a Settings **Info** tab that lists the vendor source recorded when each enabled subscription credential was imported. It reports metadata for Claude Code, Codex, and Cursor file/SQLite/Keychain sources, keeps non-secret source metadata in `VendorCredentialImportSourceStore`, and explicitly marks secret values as not displayed.

**Why**: Users need transparent visibility into which vendor credential stores Token Torch inspects without exposing tokens or touching vendor-owned credentials.

**How**: `VendorCredentialSourceInfo`, metadata-only `KeychainReader.genericPasswordMetadata`, `VendorCredentialsReader.vendorCredentialSourceInfo()`, `InfoSettingsViewController`, `InfoSettingsCopy`, `SettingsWindowController`, README, tests. Version `5.1.0`.

### 2026-07-01: Advanced reset clears vendor credential cache

**What**: Advanced **Reset Keychain…** now invalidates the in-process vendor credential cache and clears non-secret import-source metadata after deleting Token Torch-owned Keychain items.

**Why**: Without clearing the cache, the immediate interactive refresh after reset reused cached OAuth sessions and skipped re-importing/saving fresh Token Torch-owned copies, leaving providers empty after restart.

**How**: `TokenTorchKeychainMaintenance.resetTokenTorchKeychain()`, `VendorCredentialImportSourceStore.deleteAll()`, tests.

### 2026-07-01: Claude preflight re-import on stale copy

**What**: Claude Code quota fetches now attempt one read-only re-import from Claude Code before making the usage request when the Token Torch-owned copy is already stale or expired.

**Why**: Claude Code can rotate its vendor Keychain token while Token Torch still has an expired copy. If Token Torch already has permission to read the Claude Code item, it should refresh its own copy automatically instead of requiring manual reset.

**How**: `QuotaHTTP.usableSession(...)`, `ClaudeQuotaProvider.fetch(interactive:)`, tests.

### 2026-06-23: Rename test directory to token-torch-tests

**What**: Renamed `token-torchTests/` to `token-torch-tests/`. Updated `project.pbxproj` group path and active doc layout sections. Xcode test target name remains `token-torchTests`.

**Why**: Kebab-case folder name matches common repo conventions; target/bundle names unchanged.

**How**: `mv token-torchTests token-torch-tests`, `project.pbxproj`, README, AGENTS.

### 2026-06-23: Flatten app layout to repository root

**What**: Moved `TokenTorch/token-torch/`, `token-torch.xcodeproj`, `token-torchTests/`, and `exportOptions.plist` to the repository root and removed the `TokenTorch/` wrapper directory. Updated Xcode PDF paths (`pictures/`), `build.sh`, CI workflows, `buildServer.json`, README, and AGENTS.

**Why**: The extra directory added no value once SPM and CLI were gone; the repo root is the app project.

**How**: `mv TokenTorch/* .`, `project.pbxproj`, `build.sh`, workflows, docs.

### 2026-06-23: Rename Pictures to pictures

**What**: Renamed repo-root `Pictures/` to `pictures/`. Updated Xcode `project.pbxproj` PDF paths (`../pictures/`) and active doc layout sections.

**Why**: Lowercase folder name matches common repo conventions; PDFs load by bundle filename, not folder path.

**How**: Two-step `git mv` (macOS case-insensitive FS), `project.pbxproj`, README, AGENTS.

### 2026-06-23: Remove TokenTorch/.gitignore

**What**: Deleted `TokenTorch/.gitignore`. Its patterns (`build/`, `DerivedData/`, `*.xcuserstate`) live in the root `.gitignore` alongside existing `.build/` and `xcuserdata/`.

**Why**: Single repo-level ignore file; nested `.gitignore` was redundant after flattening the layout.

### 2026-06-23: Remove duplicate TokenTorch/build.sh

**What**: Deleted `TokenTorch/build.sh`. Release archive, export, and notarization use root `./build.sh --release` only.

**Why**: The in-project script duplicated root `build.sh` (release-only, different output paths) and was no longer referenced by docs or CI.

### 2026-06-23: Rename app directory to TokenTorch

**What**: Renamed `TokenTorchApp/` to `TokenTorch/` at the repository root. Updated root and CI build scripts, `buildServer.json`, README, and AGENTS.

**Why**: Shorter, clearer name now that the folder is the sole app source tree.

**How**: `mv TokenTorchApp TokenTorch`, path updates in `build.sh`, workflows, docs.

### 2026-06-23: Flatten repo layout (TokenTorchApp at root)

**What**: Moved `Sources/TokenTorchApp/` to `TokenTorchApp/` at the repository root and removed the `Sources/` folder. Updated Xcode PDF paths (`../Pictures/`), root and CI build scripts, `buildServer.json`, README, and AGENTS.

**Why**: After removing SPM and CLI, a `Sources/` wrapper added no value; the app project is the sole source tree.

**How**: `mv Sources/TokenTorchApp .`, `project.pbxproj`, `build.sh`, workflows, docs.

### 2026-06-23: App-only monolith (remove SPM package and CLI)

**What**: Removed root `Package.swift`, `TokenTorchCore` SPM library, and `token-torch-cli`. Moved Core sources into the Xcode app target under `token-torch/Core/`. Migrated unit tests to `token-torchTests` Xcode target. Removed `VendorCredentialStrategy` / CLI direct-vendor read path.

**Why**: Single shipping surface is the menu bar app; maintaining a separate package and CLI duplicated build paths and docs.

**How**: `Sources/TokenTorchApp/token-torch/Core/`, `token-torchTests/`, `project.pbxproj`, deleted `Sources/TokenTorchCli/` and `Tests/`, CI BOM, README, AGENTS. Version `5.0.0`.

### 2026-06-21: Shorter General settings pane

**What**: `SettingsStyle.generalPaneHeight` reduced from 812 to 640 so the General tab content fits without excess empty space below the providers hint.

**How**: `SettingsStyle.swift`.

### 2026-06-21: Claude Code uses Claude star icon

**What**: Claude Code subscription row, **Claude Code** menu bar icon picker option, and `<automatic>` when Claude Code is top row use `claude.pdf` (starburst). Removed `clawd.pdf` from the app bundle and all menu bar scaling for Claude Code.

**Why**: Terminal/clawd mark was hard to size in the menu bar without clipping side arms; star matches usage menu headers.

**How**: `MenuBarIconProvider.claudeCode`, `ProviderIcons.generalSettingsResourceName`, `MenuBarStatusIcon`, `project.pbxproj`, tests.

### 2026-06-21: Claude Code in menu bar icon picker

**What**: General tab **Menu bar icon** popup adds **Claude Code** (`claude.pdf`). Providers table and `<automatic>` use `claude.pdf` for the Claude Code subscription row.

**Why**: Parity with the Codex fixed icon option; Claude Code terminal mark distinct from Anthropic org branding.

**How**: `MenuBarIconProvider.claudeCode`, tests, `AGENTS.md`. Version `4.2.19`.

### 2026-06-21: Codex in menu bar icon picker

**What**: General tab **Menu bar icon** popup adds **Codex** (`codex.pdf`) as a fixed choice alongside `<automatic>`, Anthropic, OpenAI, Cursor, and Copilot.

**Why**: Users who want the Codex mark in the status item without relying on `<automatic>` provider order.

**How**: `MenuBarIconProvider.codex`, tests, `AGENTS.md`. Version `4.2.18`.

### 2026-06-21: Codex icon from brandlogos.net

**What**: Replaced `Pictures/codex.svg`/`codex.pdf` with the OpenAI Codex mark from [brandlogos.net](https://brandlogos.net/openai-codex-114434.html) (SVG source: `files.brandlogos.net/svg/KCGf0r4L58/OpenAI_Codex-logo-brandlogos-25a8d1.svg`). General-tab Providers table and menu bar icon picker still use `codex.pdf` for the Codex subscription row only.

**Why**: User requested the brandlogos.net Codex artwork instead of the prior Lobe Icons mono mark.

**How**: `Pictures/codex.svg`, `Pictures/codex.pdf`. Version `4.2.17`.

### 2026-06-21: Codex icon in General settings only

**What**: Added `Pictures/codex.pdf` (brandlogos.net OpenAI Codex mark). General-tab **Providers** table and **Menu bar icon** picker (including `<automatic>` when Codex is the top enabled row) use `codex.pdf` for the Codex subscription row. Usage menu headers, fixed **OpenAI** menu bar icon, and the OpenAI/Codex Settings toolbar tab still use `openai.pdf`.

**Why**: Codex subscription should be visually distinct from OpenAI Platform org billing without changing the provider tab branding.

**How**: `ProviderIcons.generalSettingsResourceName` / `generalSettingsImage`, `MenuBarStatusIcon`, `GeneralSettingsViewController`, `project.pbxproj`, `Pictures/codex.svg`/`codex.pdf`. Version `4.2.16`.

### 2026-06-21: Menu bar icon follows top of provider list

**What**: General tab **Menu bar icon** adds **`<automatic>`**. When selected, the status item uses the PDF for the first **enabled** row in the Providers table (`ProviderPreferences.topProviderSection`). Reordering or toggling Enabled updates the icon when this option is active.

**Why**: Users who reorder providers to prioritize one brand want the menu bar icon to track that choice without picking a fixed logo.

**How**: `MenuBarIconProvider.topOfProviderList`, `MenuBarStatusIcon`, `GeneralSettingsViewController`, `ProviderPreferences`, tests, `AGENTS.md`.

### 2026-06-21: About panel in status and app menus

**What**: Added **About Token Torch** to the status menu (grouped with Settings, separator before Quit) and the app menu (when Settings is open). `AppActions.showAbout()` activates the app and calls `orderFrontStandardAboutPanel`. `Info.plist` gains `NSHumanReadableCopyright`.

**Why**: Menu bar utilities should expose About from the status menu users already use; the app menu provides the standard macOS path while Settings is frontmost. No Settings tab — About is product metadata, not configuration.

**How**: `AppActions.swift`, `MenuBuilder.swift`, `StatusItemController.swift`, `AppDelegate.swift`, `Info.plist`, `AGENTS.md`.

### 2026-06-21: Require bullet formatting for commit bodies

**What**: Commit message bodies remain optional, but if a body is used, every body line must be a bullet point starting with `-`. The `git-workflow` skill places this rule at the top of the commit protocol and updates examples accordingly.

**Why**: Bullet-only bodies make longer commit messages consistently structured and easier to review while preserving concise body-less commits for simple changes.

**How**: `AGENTS.md` and `.agents/skills/git-workflow/SKILL.md`.

### 2026-06-21: GitHub Actions signed and notarized release workflows

**What**: Added CI release conventions for `.github/workflows/build.yml` (signed Developer ID builds on `develop` / `feature/**`, with prereleases on non-PR runs named `token-torch-build-<run>-<yyyymmdd-hhmmss>`) and `.github/workflows/release.yml` (notarized builds for `main`, with `v$(cat VERSION)` GitHub release creation after successful notarization on pushes to `main`). Both workflows generate `CHANGELOG.md` and `BILL_OF_MATERIALS.md`, include them inside the release zip, run on `macos-26` for Swift tools 6.2, and use Node 24 compatible standard actions. Added root `VERSION` as the shared release version source; CLI version flows through `AppVersion.current`, app release builds pass `MARKETING_VERSION` from `VERSION`, and `exportOptions.plist` no longer requires a provisioning profile.

**Why**: CI runners start without local signing state. Explicit workflow steps and repository secrets make certificate import, archive/export, notarization, stapling, verification, artifact upload, and release tag creation debuggable on first setup.

**How**: `.github/workflows/build.yml`, `.github/workflows/release.yml`, `VERSION`, `AppVersion.swift`, `TokenTorchCLI.swift`, `exportOptions.plist`, build scripts, Xcode project signing/version settings, README, and AGENTS.

### 2026-06-20: Defer startup refresh until network readiness

**What**: Menu bar startup and timer refreshes now wait for app-level network readiness before calling providers. Added an app `NetworkManager` using the resilient `NWPathMonitor` and actual-connectivity check pattern from Dashboard of Doom; manual refreshes still run immediately. CLI version `4.2.15`.

**Why**: Launch-at-login can run before macOS networking is ready, causing the initial provider fetch to fail even though the network appears moments later.

**How**: `NetworkManager.swift`, `MenuBarViewModel.swift`, `project.pbxproj`, `TokenTorchCLI.swift`, and `AGENTS.md`.

### 2026-06-18: Aggregate OpenAI input/output costs by model

**What**: OpenAI org billing now normalizes native `/organization/costs` line items such as `chat-latest, input` and `chat-latest, output` into one `chat-latest` cost row before summing. Non-token line items remain unchanged.

**Why**: OpenAI reports separate input/output token cost line items per model, but Token Torch should show the combined model price in the menu and CLI.

**How**: `OpenAIOrgProvider.costAggregationLabel(for:)`, `TokenTorchCLI.swift`, `README.md`, `AGENTS.md`, and focused tests. Version `4.2.14`.

### 2026-06-11: Pin Swift toolchain to 6.2

**What**: `Package.swift` `swift-tools-version` lowered from `6.4` to `6.2`. Docs require Swift 6.2 (not 6.3/6.4). No source changes needed — the codebase does not use newer-only language or PackageDescription APIs.

**Why**: Downstream builds must compile with Swift 6.2; avoid manifest or API drift tied to Xcode beta 6.4.

**How**: `Package.swift`, `AGENTS.md`, `README.md`. Version `4.2.13`.

### 2026-06-11: General tab providers table hint

**What**: Replaced the outdated hint below the General **Providers** table (which incorrectly said “Admin keys below”). New copy in `GeneralSettingsCopy.providersTableHint` explains drag-reorder, Enabled toggles, and that credentials/Admin keys live on provider tabs; uses `SettingsLayout.makeHintLabel` with measured height.

**Why**: Admin keys are on provider tabs, not the General tab; table now also covers enable/order for all six menu views including Copilot.

### 2026-06-11: arm64-only app builds

**What**: Xcode target and project `ARCHS = arm64`; scheme `buildArchitectures = ARM64`. Root `build.sh` debug destination is `platform=macOS,arch=arm64`; release archive uses `generic/platform=macOS` (xcodebuild rejects `arch` on generic "Any Mac" — arm64-only still enforced by `ARCHS`). Drops Intel (x86_64) slices from app/release builds.

**Why**: Apple Silicon-only; avoids dual-destination xcodebuild warnings and unnecessary universal binaries.

**How**: `project.pbxproj`, `token-torch.xcscheme`, `build.sh`. Version `4.2.9`.

### 2026-06-11: Advanced settings tab visual parity

**What**: Advanced tab matches provider layout: **Reset Keychain** section label, measured hint, destructive button (8pt gap). Shared hint helpers in `SettingsLayout.swift`; copy in `AdvancedSettingsCopy.swift`.

**Why**: Advanced used a bold header and fixed 88pt hint block above the button; other tabs group label, hint, and control.

**How**: `AdvancedSettingsViewController`, `SettingsLayout`, `ProviderSettingsViewController` refactor. Version `4.2.8`.

### 2026-06-11: Copilot settings tab visual parity

**What**: Copilot tab matches Anthropic/OpenAI layout: section label, measured hint, token field (8pt gap), Save/Clear. Copy moved to `ProviderSettingsCopy.personalAccessTokenHint()`.

**Why**: Copilot used a fixed-height intro block above the label; other provider tabs group explanatory text with their inputs.

**How**: `ProviderSettingsViewController`, `SettingsStyle.copilotPaneHeight`. Version `4.2.7`.

### 2026-06-11: OpenAI provider tab settings copy

**What**: OpenAI (Codex) settings tab matches Anthropic: Codex-specific reset hint under the button, Admin API key guidance (platform.openai.com Admin keys, regular keys return 401), and explanatory text grouped under the additional-model-usage toggle.

**Why**: Parity with the Anthropic tab; OpenAI org billing needs the same explicit Admin key instructions.

**How**: `ProviderSettingsCopy` codex strings, `ProviderSettingsViewController` toggle hint. Version `4.2.3`.

### 2026-06-11: Anthropic provider tab settings copy

**What**: Claude settings tab groups **Reset subscription credentials** with Claude Code-specific explanatory text directly beneath the button. Admin API key field adds guidance (Anthropic Console Admin key, not regular API key). Codex/Cursor reset and Codex admin hints use the same layout via `ProviderSettingsCopy`.

**Why**: Generic multi-vendor reset text was unclear on the Anthropic tab; org billing needs explicit Admin key setup instructions.

**How**: `ProviderSettingsCopy.swift`, `ProviderSettingsViewController` layout. Version `4.2.2`.

### 2026-06-11: Start at login

**What**: General tab adds **Start at login**. Checked state registers Token Torch via `SMAppService.mainApp`; unchecked unregisters. If macOS requires approval, an alert offers to open Login Items in System Settings.

**Why**: Menu bar utilities should launch automatically after sign-in without manual setup.

**How**: `LoginItemRegistration.swift`, `GeneralSettingsViewController`. Version `4.2.0`.

### 2026-06-11: Fix VAT not applied in menu

**What**: VAT rate now saves when the field loses focus (not only on Enter). Entering a positive rate auto-enables **Automatically deduct VAT**. Plan list prices (`Pro · $20/mo`) go through `DisplayPriceOptions.formatPlanPrice`. Display-only changes repopulate the cached menu even when closed.

**Why**: Users entered a rate and still saw gross prices because the rate was not persisted until Enter, plan prices bypassed VAT, and deduction required manually enabling the toggle.

**How**: `GeneralSettingsViewController` (`NSTextFieldDelegate`, `viewWillDisappear`), `ReportLabels.planSummary(pricing:)`, `StatusItemController.displayChanged`, `DisplayPriceOptions.formatPlanPrice`. Version `4.1.10`.

### 2026-06-10: VAT rate and gross/net price display

**What**: General tab adds **VAT rate (%)** and **Automatically deduct VAT**. Persisted in `ProviderPreferences`; menu prices use `DisplayPriceOptions` (vendor amounts are gross incl. VAT; deduct applies `/ (1 + VAT/100)` after currency conversion).

**Why**: Users see vendor gross prices by default and can optionally show net ex-VAT for bookkeeping.

### 2026-06-10: build.sh defaults to Debug

**What**: Root `build.sh` with no flags runs an Xcode Debug build to `Sources/TokenTorchApp/.build/Products/Debug/Token Torch.app`. Release archive/export/notarize requires `--release` (`--notarize` implies release). `--release` always cleans release artifacts first.

**Why**: Local development should be the default; distribution builds are opt-in.

### 2026-06-10: Configurable menu bar icon

**What**: General tab adds **Menu bar icon** picker (Anthropic, OpenAI, Cursor, Copilot). Persisted as `ProviderPreferences.menuBarIcon` (`MenuBarIconProvider` in Core); `MenuBarStatusIcon` loads the matching PDF; changing posts `tokenTorchDisplayChanged`.

**Why**: Users want the status item to reflect their primary provider without editing code.

### 2026-06-10: macOS 15 minimum deployment target

**What**: Lowered the Token Torch app and TokenTorchCore SPM platform minimum from macOS 27 to macOS 15 (`MACOSX_DEPLOYMENT_TARGET` in `project.pbxproj`, `Package.swift` `.macOS(.v15)`).

**Why**: macOS 27 was too restrictive; macOS 15 (Sequoia) is the intended floor for current builds.

### 2026-06-10: Remove Claude long-lived token

**What**: Reverted the optional Claude Code long-lived token (`claude setup-token`) Settings field, Keychain storage (`AppKeyKind.longLivedToken`), orchestrator bypass, and OAuth fallback path. Claude subscription quota again uses vendor OAuth credentials only.

**Why**: Setup-tokens lack OAuth scopes for `/api/oauth/usage` (HTTP 403); the feature did not work reliably and added complexity.

### 2026-06-10: Copilot PAT permission docs — Read-only is correct

**What**: Settings/CLI/error copy now says Account **Copilot requests (Read-only)** instead of “Read and write”. Repository access guidance uses GitHub’s real options (e.g. Public repositories only), not a nonexistent “No repositories” setting.

**Why**: GitHub’s fine-grained PAT UI only exposes Read-only for Copilot requests when reading quota; write is for making Copilot API calls Token Torch does not perform.

### 2026-06-10: Copilot fine-grained PAT auth + logging

**What**: GitHub Copilot quota now requires a fine-grained PAT (`github_pat_…`) with Account permission **Copilot requests**; classic `ghp_` / `read:user` tokens are rejected up front with a clear error. Auth header switched from `Authorization: token` to `Bearer`. Added `GitHubPersonalAccessToken` validation, `TokenTorchLog.copilot` os.Logger diagnostics (token kind/length prefix, HTTP status, plan on success), and richer 401 messages parsing GitHub's JSON `message`. Settings/CLI copy updated.

**Why**: Users pasting classic PATs per old docs got silent HTTP 401; GitHub Copilot CLI docs confirm classic tokens are rejected by `/copilot_internal/user`.

### 2026-06-10: macOS 27 minimum deployment target

**What**: Raised the Token Torch app and TokenTorchCore SPM platform minimum from macOS 14 to macOS 27 (`MACOSX_DEPLOYMENT_TARGET` in `project.pbxproj`, `Package.swift` `.macOS(.v27)` with `swift-tools-version: 6.4`). CLI version bumped to `4.0.0` (breaking platform requirement).

**Why**: Target the current macOS 27 SDK/Xcode beta toolchain the project is built with.

### 2026-06-10: build.sh fails loudly when Xcode is missing

**What**: Root `build.sh` now calls `require_xcode` before any build steps. If `xcodebuild` is unavailable (e.g. `xcode-select` points at Command Line Tools only), the script prints the active developer directory, suggests `sudo xcode-select -s …` for any installed `Xcode.app` / `Xcode-beta.app`, and shows a one-off `DEVELOPER_DIR=… ./build.sh` alternative. Version lookup uses a single `-showBuildSettings` pass with explicit errors instead of `2>/dev/null` + silent `set -e` exit.

**Why**: Archive/export requires full Xcode; the old script exited immediately with no output when CLT was active.

### 2026-06-10: Release build output under .build

**What**: Root `build.sh` now writes archive, export, and notarization zip under `.build/` (same directory tree as SPM), instead of `./build/`. `--clean` removes only release artifacts (`.xcarchive`, `export/`, `TokenTorch.zip`), not the whole `.build/` tree.

**Why**: One ignored build directory at the repo root; avoids a separate `build/` folder.

### 2026-06-02: Repo-root build.sh for Token Torch release

**What**: Replaced the copied Senor Particle `build.sh` at the repository root with a Token Torch release script. It archives `token-torch` (Release), exports with `Sources/TokenTorchApp/ExportOptions.plist` (Developer ID, `com.panjas.tokentorch`), and optionally notarizes via `TokenTorch-Notarize` (override with `NOTARIZE_PROFILE`). Build output goes to `.build/` at the repo root (alongside SPM artifacts).

**Why**: Root-level release workflow should match the product; paths are anchored to the script location so it runs from anywhere.

**How**: `build.sh` at repo root (same options as `Sources/TokenTorchApp/build.sh`: `--clean`, `--notarize`, notary profile check). AGENTS build commands updated to use `./build.sh`.

### 2026-06-02: Match Settings toolbar provider icons to SF Symbol size

**What**: The provider PDF toolbar icons (Anthropic/OpenAI/Cursor/Copilot) in the Settings window rendered much larger (~25-35pt ink) and inconsistently versus the neighboring SF Symbol items (General `gearshape`, Advanced `wrench.and.screwdriver`, ~17-19pt). They now render at the SF Symbol size.

**Why**: Visual consistency across the toolbar; the provider bitmaps should match the symbols' displayed size.

**How**: A `.preference`-style `NSToolbar` **upscales** non-symbol (PDF/bitmap) item images to fill its icon slot (~35pt) while leaving SF Symbols at their configured point size — so setting `NSImage.size` on the PDFs has no effect (confirmed: PDFs created at 16pt still rendered 25-35pt; measured from app screenshots since `screencapture`/`cacheDisplay` readback was unavailable). Fix: `ProviderIcons.paddedToolbarImage(named:)` composites each logo into a transparent square canvas (`SettingsStyle.toolbarProviderCanvasSide` = 40, wider than the slot so the toolbar stops upscaling) with the logo aspect-fitted into a centered `toolbarProviderLogoBox` (23) box; the toolbar then downscales the canvas to its slot, landing logos at ~20pt to match the symbols. Verified composited boxes offscreen (anthropic 23x17, openai 23x23, cursor 21x23, copilot 23x20). Version `3.20.7`.

### 2026-06-02: GitHub Copilot subscription quota provider

**What**: Added GitHub Copilot as the sixth menu view (subscription-only). Users paste a classic GitHub PAT with `read:user` scope in Settings (Admin-key UX via `AppKeychainStore.personalAccessToken`); CLI adds `copilot --quota` with `-t` / `GITHUB_TOKEN` / `COPILOT_TOKEN`. Maps `GET /copilot_internal/user` into `SubscriptionQuotaReport`: **AI Credits** row from `premium_interactions`, free-tier Chat/Completions from `monthly_quotas`/`limited_user_quotas`, plan header via `PlanBranding.copilot`/`copilotPrice`, billing cycle from `assigned_date`/`quota_reset_date_utc`. Skips `unlimited: true` snapshots (not 0% used). Icon: `Pictures/githubcopilot.pdf`.

**Why**: Post–June 2026 AI Credits migration; spike validated `read:user` PAT on Copilot Max.

**How**: `CopilotQuotaProvider`, `ProviderID.copilot`, `UsageOrchestrator` PAT path (no `VendorCredentialImporter`), Copilot Settings tab, `ReportLabels`/`MenuBuilder`/`TerminalDisplay` AI Credits label, tests with `individual_max` fixture. Version `3.20.0`.

### 2026-06-02: Rename subscription captions to Claude Code / Codex

**What**: The two subscription menu/CLI captions were renamed: Claude `Claude` -> `Claude Code`, and Codex/ChatGPT `ChatGPT` -> `Codex`. The org-billing captions (`Anthropic API`, `OpenAI Platform`) and Cursor are unchanged. This reverts the earlier 2026-05-31 shortenings ("Claude Code" -> "Claude", "ChatGPT" -> "Codex"... see those entries).

**How**: Menu source of truth `ReportLabels.heading(provider:kind:)` (`.claude` subscription -> "Claude Code"; `.codex` subscription -> "Codex"). For CLI parity the underlying `SubscriptionQuotaReport.forProvider(...)` strings were also updated (`ClaudeQuotaProvider` -> "Claude Code", `CodexQuotaProvider` -> "Codex"), which flows into `TerminalDisplay.subscriptionTitle`. No comparison logic keys off these strings (only `== "Cursor"`/`"OpenAI"` are used), so no behavior change. Version `3.19.3`.

### 2026-06-01: Enable refetches, disable is display-only

**What**: Toggling a provider's Enabled checkbox now behaves asymmetrically: enabling (off->on) posts `tokenTorchRefreshRequested` (interactive refetch, since the last fetch omitted that view), while disabling (on->off) posts `tokenTorchDisplayChanged` (no network call). To make the display-only path drop a disabled view, `MenuBuilder.populate` now filters the flattened sections by `prefs.isSectionEnabled(...)` so a still-cached but now-disabled report is not rendered.

**Why**: Disabling should be instant and free; only enabling needs data.

**How**: `GeneralSettingsViewController.enabledToggled(_:)` branches on the new state; `MenuBuilder.populate` adds the `isSectionEnabled` filter. Version `3.19.2`.

### 2026-06-01: Rename Providers table "Menu View" column to "Provider"

**What**: Renamed the first column header of the General-tab Providers table from "Menu View" to "Provider". Display-only; `viewColumn.title` in `GeneralSettingsViewController`. Version `3.19.1`.

### 2026-06-01: Providers table in Settings (enable + order in one place)

**What**: The General-tab provider list is now a proper headered `NSTableView` titled "Providers" with three columns — **Provider** (icon + caption), **Type** (Subscription / API billing), and **Enabled** (checkbox) — over the five menu-view rows. The per-provider enable toggles ("Enable subscription quota" / "Enable API billing") were removed from the provider tabs and replaced by the table's Enabled checkboxes; rows stay drag-reorderable. Toggling a checkbox saves and posts `tokenTorchRefreshRequested` so the menu updates immediately (enabling a subscription view may show a one-time Keychain prompt). Provider tabs now hold only reset-credentials, the Codex "Show additional model usage" checkbox, and the Admin API key field; their pane heights shrank accordingly (`providerPaneHeight` 700->380, `providerQuotaOnlyPaneHeight` 520->240).

**Why**: Centralizing enable/disable next to ordering makes turning views on and off far more convenient than hunting through provider tabs.

**How**: Core `ProviderPreferences.isSectionEnabled(_:)`/`setSection(_:enabled:)` map a `ProviderSection` to the correct `ProviderModeFlags` bit (subscription vs org). `GeneralSettingsViewController` builds the three columns with per-column cell factories (`makeViewCell`/`makeTypeCell`/`makeEnabledCell`) and an `enabledToggled(_:)` handler that resolves the live row via `tableView.row(for:)`. `ReportLabels.typeLabel(_:)` provides the Type strings (display stays out of Core). `ProviderSettingsViewController` dropped `subscriptionToggle`/`orgToggle`/`toggleChanged`/`saveFlags`; `resetCredentials` reads the flag locally. Added a Core test for the enable mapping. Version `3.19.0`.

### 2026-06-01: Reorder all five menu views (per section, not per provider)

**What**: The Settings -> General order list now arranges the **five** menu views independently — Claude, Anthropic API, ChatGPT, OpenAI Platform, Cursor — instead of the three providers. Each row uses the exact caption shown in the menu, and the menu renders the sections in that order (subscription and org-billing views of the same provider can now be separated and interleaved with others).

**Why**: A provider can contribute two distinct menu sections (subscription + org billing); users want to arrange those five sections freely.

**How**: New Core model `ProviderSection` (`provider` + `ProviderSectionKind` {`subscription`, `orgBilling`}) with `ProviderSection.allSections` (the five valid combos; Cursor has no org). `ProviderPreferences.providerOrder: [ProviderID]` was replaced by `sectionOrder: [ProviderSection]` (default `allSections`, backward-compatible `decodeIfPresent`) with `orderedSections()` (drops invalid, appends missing), `setSectionOrder(_:)`, `sectionOrderIndex(of:)`, and `providerOrderIndex(of:)` (earliest section index, for ordering orchestrator fetch results). `ProviderReport.sectionKind` maps a report to its view. `MenuBuilder.populate` now flattens every present `(provider, report)` into sections and sorts by `sectionOrderIndex` (dropping the old per-provider grouping); `appendProviderSection` was removed. Caption is a single source of truth: `ReportLabels.heading(provider:kind:)` (the `report` overload delegates to it) is used by both the menu header and the Settings list, with matching icons via `ProviderIcons.image(for:section:)`. Settings list (`GeneralSettingsViewController`) now lists `[ProviderSection]`. Tests updated/added for `allSections`, legacy decode default, normalization, and coding round-trip. Version `3.18.0`.

### 2026-06-01: Provider order reorder lives in Settings only

**What**: Kept the Settings -> General drag-reorderable provider list and removed the in-menu up/down reorder chevrons. The menu still renders providers in the saved order; it just no longer offers reordering controls inline.

**Why**: After comparing the two reorder UIs, the Settings list is the keeper; the in-menu chevrons (a workaround for NSMenu not supporting reliable drag) were redundant.

**How**: Reverted `UsageMenuItemViews.providerHeader` to its plain (no-chevron) form and deleted `ProviderHeaderView`; reverted `MenuBuilder.appendProviderSection`/`appendReport` signatures and removed `moveProvider(_:by:among:)`. The order-based sort in `MenuBuilder.populate` and `UsageOrchestrator.fetchAll`, plus all `ProviderPreferences.providerOrder` plumbing and tests, are unchanged. Version `3.17.1`.

### 2026-06-01: User-configurable provider order

**What**: Users can arrange the order of provider sections in the menu bar. Two reorder UIs were added (to be compared, then one kept): a drag-reorderable provider list in Settings -> General, and per-section move up/down chevrons on each provider header in the menu. The Settings provider tabs (Claude/Codex/Cursor toolbar) stay in fixed order.

**Why**: Let users prioritize the providers they care about most at the top of the menu.

**How**: New `ProviderPreferences.providerOrder: [ProviderID]` (default `ProviderID.allCases`, backward-compatible `decodeIfPresent`), normalized via `orderedProviders()` (drops unknown ids, appends any missing case) with `setProviderOrder(_:)`/`orderIndex(of:)` helpers. `UsageOrchestrator.fetchAll` now sorts results by `orderIndex`; `MenuBuilder.populate` also sorts the cached `result.results` by the current order so a display-only rebuild reorders instantly. Settings list is an `NSTableView` with row drag-reordering in `GeneralSettingsViewController`; on drop it saves and posts `tokenTorchDisplayChanged`. In-menu reorder: `UsageMenuItemViews.providerHeader` gained optional up/down chevrons backed by `ProviderHeaderView` (a custom `NSView` that hit-tests `mouseUp` itself, because `NSMenu`'s tracking loop makes native drag unreliable and a mid-drag rebuild would destroy the dragged view); `MenuBuilder.moveProvider(_:by:among:)` swaps adjacent displayed providers in the persisted order (hidden providers keep their slots) and posts `tokenTorchDisplayChanged`. CLI is single-provider per invocation, so no CLI change. Tests added for legacy decode default, `orderedProviders()` normalization, and coding round-trip. Version `3.17.0`.

### 2026-06-01: Rename CLI folder/target to TokenTorchCli

**What**: Renamed `Sources/token-torch-cli/` to `Sources/TokenTorchCli/` and the SPM target `token-torch-cli` -> `TokenTorchCli`. The executable **product** name stays `token-torch-cli`, so the CLI command and binary path (`.build/debug/token-torch-cli`) are unchanged.

**Why**: Consistent PascalCase target/folder naming alongside `TokenTorchCore` / `TokenTorchApp`.

**How**: Moved the folder; in `Package.swift` the `.executable(name: "token-torch-cli", targets: ["TokenTorchCli"])` product keeps the command name while the target/folder match by convention (no `path:` override). Updated doc references. Verified `swift build` (binary still `token-torch-cli`) and `swift test` (35 pass). Version `3.16.2`.

### 2026-06-01: Rename app folder to TokenTorchApp

**What**: Renamed `Sources/token-torch-app/` to `Sources/TokenTorchApp/`. The Xcode project (`token-torch.xcodeproj`) and scheme (`token-torch`) names are unchanged.

**Why**: Consistent PascalCase naming alongside `TokenTorchCore`.

**How**: Moved the folder (same depth, so the project's relative paths `../..` package ref and `../../Pictures/*` icons stay valid); updated the absolute paths in local `buildServer.json` and all doc references (README, AGENTS, build.sh comment). Verified clean Xcode build and `swift build`. Version `3.16.1`.

### 2026-06-01: Refresh interval options up to 1 day

**What**: The Settings refresh-interval picker now offers 5, 10, 15, 30, 60 minutes and 3, 6, 12 hours, 1 day (instead of every 5 minutes from 5-120). A saved interval that is no longer offered snaps to the nearest available option on open.

**How**: `GeneralSettingsViewController.intervalOptions` (title + minutes; hours stored as minutes, 1 day = 1440); `viewWillAppear` migrates legacy values via nearest-minutes match. Version `3.16.0`.

### 2026-06-01: Fix off-by-one org billing cycle dates

**What**: The Anthropic/OpenAI org billing cycle showed dates one day early (e.g. `2026-05-31 -> 2026-06-29` instead of `2026-06-01 -> 2026-06-30`) on machines with a positive UTC offset.

**Why**: `DateRange.firstDay` / `lastDayOfMonth` (and the parse calendar) constructed month-boundary `Date`s with a calendar in the local time zone, but formatted them with a UTC `DateFormatter`. At UTC+2, `2026-06-01 00:00` local is `2026-05-31 22:00` UTC, so it printed as the previous day.

**How**: Set `TimeZone(secondsFromGMT: 0)` on every calendar used to build month-boundary dates in `DateRange`. Added `parseDateRangeMonthIsNotOffByOne` test. Version `3.15.9`.

### 2026-06-01: New app icon

**What**: Replaced the `AppIcon.appiconset` artwork with a new torch/dollar-flame icon. Generated all ten macOS sizes (16-512 @1x/@2x) from `Pictures/Icon-macOS-Default-1024x1024@1x.png` via `sips`.

**How**: Resized into the existing filenames referenced by `Contents.json`; no `Contents.json` change needed. Version `3.15.8`.

### 2026-05-31: Compact caption-less rows

**What**: The wider inter-item spacing now applies only to rows that have an attached caption. Rows without a caption are compact again (smaller padding), so the menu stays short for the screen when many providers are enabled, while caption groups still read as distinct.

**How**: `UsageMenuItemViews.twoColumnRow` adds `rowSpacing` below the item only when a caption is present; caption-less rows use a small symmetric `topPad` (3pt). Version `3.15.7`.

### 2026-05-31: Wider gaps between menu items

**What**: Increased the vertical spacing between distinct menu rows so that each row and its attached caption read as one group, clearly separated from the next item. The row->caption gap stays tight (~2pt); the item->item gap is larger.

**How**: `UsageMenuItemViews` adds a uniform `rowSpacing` (7pt) bottom padding to every `twoColumnRow` (cost rows, captions, bold rows); attached captions are positioned above that padding so they stay glued to their row. Version `3.15.6`.

### 2026-05-31: Captions hug the row they describe

**What**: Sub-row captions (the Cursor "Bonus" caption, and the reset/"resets once the window starts" captions under the Claude/ChatGPT 5-hour and 7-day windows) now visually attach to the row directly above them instead of floating midway between rows. Reduces ambiguity about which row a caption belongs to.

**How**: `UsageMenuItemViews.costRow` / `twoColumnRow` gained an optional `caption:` parameter that renders the caption *inside the same menu item*, directly beneath the main row with a ~2pt gap, so there is no inter-item padding between a row and its caption. Used for the Claude/ChatGPT window reset captions in `MenuBuilder` (non-Cursor branch) and the Cursor Bonus caption. The standalone `caption` style (billing cycle, headers) is unchanged. Menu-only; CLI lines are already adjacent. Iterated `3.15.3` (separate 16pt caption, too dense) -> `3.15.4` (full-height top-aligned) -> `3.15.5` (caption merged into the row item for the tightest attachment).

### 2026-05-31: Clarify Cursor "Total usage value" / "Bonus" / "Credits"

**What**: Renamed the Cursor "Total spend" row to "Total usage value" (it's `includedSpend + bonusSpend` = the total dollar-value of usage at provider rates, which can exceed the included limit). Added a static caption under Bonus: "Free usage beyond what you've purchased". Reordered the rows so the order is now Total usage value -> Bonus (+ caption) -> Credits (the Credits/"API allowance" row moved to the bottom). The three percentage meters are unchanged — they faithfully mirror Cursor's own dashboard, and the API meter is the correct basis for the Credits value.

**How**: `MenuBuilder.appendCursorSubscription` (rename, caption, move Credits block below Bonus); `TerminalDisplay` (rename, caption, move the `apiAllowance`/"API allowance" block below Total/Bonus). Display-only; no model changes. Version `3.15.2`.

### 2026-05-31: Swap Claude "Extra usage" / "On-demand credits" order

**What**: In the Claude subscription view, "Extra usage" (notes) now renders before "On-demand credits" (credits) in both the menu and the CLI. No effect on other providers (ChatGPT has no on-demand credits row).

**How**: Reordered the notes loop ahead of the credits row in `MenuBuilder` (non-Cursor branch); swapped `printSubscriptionNotes`/`printSubscriptionCredits` order in `TerminalDisplay`. Version `3.15.1`.

### 2026-05-31: Cursor "Total spend" + "Bonus" rows

**What**: The Cursor subscription view now shows two new rows below "Credits": **Total spend** (`planUsage.totalSpend`, the real usage including bonus, e.g. `$573.18`) and **Bonus** (`planUsage.bonusSpend`, free provider usage beyond purchased, shown only when > 0, e.g. `$173.18`). Surfaces fields that were already in the `GetCurrentPeriodUsage` response but previously unused. The `bonusTooltip`/`displayMessage` text is intentionally not surfaced in the menu.

**How**: Decoded `totalSpend`/`bonusSpend` in `CursorQuotaProvider.CursorPlanUsage`; added `totalSpendCents`/`bonusSpendCents` to `SubscriptionQuotaReport` and set them in `mapUsage`; rendered rows in `MenuBuilder.appendCursorSubscription` and CLI lines in `TerminalDisplay`. Test fixture updated in `mapCursorIndividualUsage`. Version `3.15.0`.

### 2026-05-31: Shorten Cursor caption to provider name

**What**: Cursor subscription heading changed from "Cursor Plan" to "Cursor" (matching the "Claude"/"ChatGPT" caption style). Org caption unchanged.

**How**: `ReportLabels.heading`. Version `3.14.6`.

### 2026-05-31: Placeholder caption for windows with no reset time

**What**: Windows whose `resets_at` is null (e.g. an idle Claude 5-hour window — the API only sets a reset time once the window is active) now show "resets once the window starts" instead of nothing (menu) / "resets unknown" (CLI). Confirmed against the raw `/api/oauth/usage` response: idle `five_hour` returns `utilization: 0, resets_at: null`.

**How**: `MenuFormat.noResetCaption` + an else branch in `MenuBuilder` window loop; `TerminalDisplay.printQuotaWindow` placeholder text. Version `3.14.5`.

### 2026-05-31: Always show Claude 5-hour and 7-day windows

**What**: The Claude 5-hour window disappeared when it had no recent activity (0% used, no active reset) because `skipIfEmpty` dropped empty windows. The primary 5-hour and 7-day windows now always show; the optional windows (Opus/Sonnet/Cowork/Design/OAuth apps/Tangelo/Iguana/promo) still hide when empty.

**How**: `ClaudeQuotaProvider.pushWindow` gained a `skipIfEmpty` parameter (default true); the 5-hour and 7-day calls pass `false`. Version `3.14.4`.

### 2026-05-31: Menu rows size value column to content

**What**: Long two-column values (e.g. the Cursor "Credits" row `$339.97/$400.00 (85% used)`) were truncated by a fixed 40%-width value column. The value column now sizes to its natural width and the label takes the remainder (reserving a label minimum), so long values fit.

**How**: Rewrote `UsageMenuItemViews.twoColumnRow` layout (measure value/label via `sizeToFit`, cap label at 45% of available width). Version `3.14.3`.

### 2026-05-31: Fix Cursor Credits used amount

**What**: The Cursor "Credits" row was showing `$400.00/$400.00` because it preferred `periodSpendCents` (which equals the included allowance for this plan). It now uses the same source as the old Grand Total — `apiAllowance` (or `dollarUsage` for team) — so the used amount is the real spend, e.g. `$333.51/$400.00 (83% used)`.

**How**: `ReportLabels.cursorCreditsLabel` now reads used/limit/percent from `apiAllowance ?? dollarUsage`. Version `3.14.2`.

### 2026-05-31: Cursor Credits row spacing + "used" suffix

**What**: Removed the blank spacer between "Included API usage" and the Cursor "Credits" row, and the credits percentage now reads "(NN% used)" to match Claude's on-demand credits.

**How**: `MenuBuilder.appendCursorSubscription` (dropped the `menuSpacer`), `ReportLabels.cursorCreditsLabel` (percent suffix). Version `3.14.1`.

### 2026-05-31: Cursor "Credits" row replaces menu Grand Total

**What**: The Cursor menu section no longer shows a "Grand Total" row. Instead a "Credits" row shows spend against the included allowance, styled like Claude's on-demand credits, e.g. `$333.51/$400.00 (83%)`.

**How**: New `ReportLabels.cursorCreditsLabel` (used = `periodSpendCents` ?? `apiAllowance.usedCents` ?? `dollarUsage.usedCents`; limit = `includedAllowanceCents` ?? `dollarUsage.limitCents`; self-consistent percent from those). `MenuBuilder.appendCursorSubscription` renders it via `costRow(label: "Credits", …)`; removed the now-unused `cursorGrandTotalLabel`. `grandTotalRow` is retained for org billing. CLI Cursor output (separate "API allowance" line) is unchanged. Version `3.14.0`.

### 2026-05-31: Empty state only when no provider is enabled

**What**: "No enabled providers. Configure in Settings." now shows only when no provider has subscription quota or org billing enabled (previously it appeared whenever there was no result). When at least one provider is enabled, the menu shows data or the "Fetching data…" spinner instead.

**How**: Added `ProviderPreferences.hasAnyEnabledProvider`; `MenuBuilder.populate` short-circuits to the empty state (plus command items) only when it's false. Reworded the row. Version `3.13.3`.

### 2026-05-31: "Fetching data…" loading state replaces empty state

**What**: While a fetch is running (including the initial load at app start), the menu shows a single spinner row reading "Fetching data…" instead of "No enabled providers. Open Settings." The empty-state row now only appears when not loading and there is no result. The header reads "Fetching data…" whenever `isLoading`, otherwise "Updated <time>".

**How**: `UsageMenuItemViews.header` now picks its text from loading/result state; `MenuBuilder.populate` skips the empty state while loading and omits the leading separator when there are no provider rows. Version `3.13.2`.

### 2026-05-31: Live menu updates while the menu is open

**What**: The menu bar dropdown now updates in place when a refresh finishes while the menu is open (previously the on-screen menu stayed frozen until dismissed and reopened).

**Why**: The status item showed a *cached* `NSMenu` via `popUp`, so `rebuildMenu()` only swapped the cached instance and never touched the visible one; additionally, fetch completions delivered on the default run loop mode are starved while AppKit runs its nested menu-tracking loop. Same root cause/fix as Señor Particle.

**How**: `StatusItemController` now owns a persistent `NSMenu` assigned to `statusItem.menu`, conforms to `NSMenuDelegate` (tracks open state via `menuWillOpen`/`menuDidClose`), and repopulates that live instance in place. `MenuBuilder.populate(_:model:)` rebuilds menu contents in place (`buildMenu` is a thin wrapper). New `MenuTrackingRefresh.perform` schedules updates on `RunLoop.main` `.common` modes (with `MainActor.assumeIsolated`) so they apply during tracking; `MenuBarViewModel.refresh` delivers its completion through it. Version `3.13.1`.

### 2026-05-31: Subscription monthly price next to plan tier

**What**: Claude and ChatGPT subscriptions now show a fixed monthly USD list price next to the plan tier (like Cursor already did), e.g. `Pro · $20/mo`, `Pro Lite · $100/mo`, `Max 20x · $200/mo`. ChatGPT `plan_type`: go=$8, plus=$20, prolite=$100 (Pro 5x), pro=$200 (Pro 20x); Claude: pro=$20, max 5x=$100, max 20x=$200. Free/per-seat/custom/enterprise tiers and Max with unknown multiplier show no price.

**Why**: No provider API returns a price, so this is a hardcoded USD map keyed off the same plan codes as the brand names. These are list prices and do not reflect annual/regional/mobile/tax billing.

**How**: `PlanBranding.chatGPTPrice` / `PlanBranding.claudePrice`; wired into `CodexQuotaProvider.mapUsage` and `ClaudeQuotaProvider.mapUsage` via `report.planPrice`. Display layers (`ReportLabels.planSummary`, `TerminalDisplay.subscriptionTitle`) already render `tier · price`. Version `3.13.0`.

### 2026-05-31: Tighten On-demand credits separator

**What**: Removed the spaces around `/` in the Claude "On-demand credits" menu row (`used / limit` -> `used/limit`).

**How**: `ReportLabels.creditsLabel`. Version `3.12.2`.

### 2026-05-31: Shorten subscription captions to provider name

**What**: Menu subscription headings shortened: "Claude & Claude Code" -> "Claude", "ChatGPT & Codex" -> "ChatGPT". Org captions ("Anthropic API", "OpenAI Platform") unchanged.

**How**: `ReportLabels.heading`. Version `3.12.1`.

### 2026-05-31: Plan brand-name mapping

**What**: Raw plan codes now render as official brand names. ChatGPT `plan_type` -> Go / Plus / Pro / Pro Lite (`prolite`) / Team / Business / Enterprise / Education; Claude `subscriptionType` -> Pro / Max, with the Max usage multiplier (`Max 5x` / `Max 20x`) parsed from `rateLimitTier`. Unknown codes fall back to a capitalized form. No provider API returns brand names directly, so this is a client-side map (same approach as Codex CLI / CodexBar).

**Why**: The menu header and CLI title previously showed internal codes (`prolite`, `pro`, `max`) instead of the user-facing tier names.

**How**: New `PlanBranding` utility (`Sources/TokenTorchCore/Utilities/PlanBranding.swift`); wired in `CodexQuotaProvider.mapUsage` and `ClaudeQuotaProvider.mapUsage`. Added `rateLimitTier` to `OAuthSession`, the Claude credentials parse, `TokenTorchVendorCredentialStore` copy, and `VendorCredentialImporter` (old Token Torch-owned copies decode `rateLimitTier` as nil and show plain "Max" until re-import). Version `3.12.0`.

### 2026-05-31: Show plan tier for all subscriptions in menu header

**What**: The plan/subscription tier (e.g. Claude "pro", ChatGPT "prolite") now appears as the trailing summary next to the provider caption in the menu, like the Cursor plan already did. Generalized `ReportLabels.cursorPlanSummary` -> `planSummary` and applied it to every subscription report (not just Cursor).

**How**: `ReportLabels.swift`, `MenuBuilder.swift`. Version `3.11.2`.

### 2026-05-31: Menu window row restyle + Spark setting moved to OpenAI tab

**What**: Menu subscription window rows now use the `costRow` style (matching "On-demand credits"/"Extra usage") with the percent in `.labelColor` instead of the red/yellow/green meter color. Removed the now-unused `UsageMenuItemViews.quotaRow` and `MenuFormat.percentColor`. Moved the `showAdditionalModelUsage` checkbox from the General tab to the OpenAI (codex) provider tab, since it only affects ChatGPT/Codex.

**How**: `MenuBuilder.swift`, `UsageMenuItemViews.swift`, `MenuFormat.swift`, `GeneralSettingsViewController.swift` (reverted), `ProviderSettingsViewController.swift` (codex-only checkbox). Version `3.11.1`.

### 2026-05-31: Opt-in additional model usage (Codex Spark)

**What**: ChatGPT `additional_rate_limits` (e.g. `GPT-5.3-Codex-Spark`) now populate a separate `SubscriptionQuotaReport.additionalWindows` instead of the main `windows`. New General-tab setting `showAdditionalModelUsage` (`ProviderPreferences`, default off, backward-compatible decode) gates whether the menu lists these windows. The CLI always prints `additionalWindows` after the main windows. Toggling posts `tokenTorchDisplayChanged` (display-only rebuild, no refetch).

**Why**: Per-model extra windows are noise for most users; opt-in keeps the menu clean by default while preserving the data.

**How**: `QuotaModels.swift` (`additionalWindows`), `CodexQuotaProvider.swift`, `ProviderPreferences.swift`, `GeneralSettingsViewController.swift` (checkbox), `MenuBuilder.swift` (threads `showAdditional`), `TerminalDisplay.swift`. Test updated to assert Spark lands in `additionalWindows`. Version `3.11.0`.

### 2026-05-31: Reset dates in menu, Claude User-Agent, provider rename, meaningful-only notes

**What**: (1) Menu bar now shows each subscription window's reset date as a dimmed caption beneath the percent row (styled like org "Billing cycle"), with absolute UTC time + relative countdown (`MenuFormat.resetCaption`/`relativeReset`); previously only the CLI showed resets. (2) `ClaudeQuotaProvider` sends `User-Agent: claude-code/*` (`AppBrand.claudeUsageUserAgent`) — the undocumented `/api/oauth/usage` endpoint 429s non-`claude-code` agents, so this protects reset-date/usage visibility. (3) Renamed the Claude subscription report label `Claude Code` -> `Claude` (the unified limits cover chat, Code, Cowork, design; not just Code). (4) ChatGPT `code_review_rate_limit` re-added as windows when non-null (D1). (5) `rate_limit_reached_type` mapped to friendly labels (`primary`->"5-hour limit", `secondary`->"weekly limit") (D4). (6) ChatGPT boolean status notes (`allowed`/`limit_reached`/`unlimited`/`overage_limit_reached`/`spend_control.reached`) now appear only when meaningful (limited/capped/positive), removing healthy-state noise like "Allowed yes" (D7).

**Why**: Reset dates are a primary user need and were missing from the menu; the missing User-Agent was the likely root cause of earlier Claude 429s; the old label undersold the subscription scope; the always-on boolean rows were noise.

**How**: `AppBrand.swift`, `ClaudeQuotaProvider.swift`, `CodexQuotaProvider.swift`, `MenuFormat.swift`, `MenuBuilder.swift`, `TokenTorchCLI.swift`. Tests: ChatGPT healthy-vs-limited notes, code-review windows. Version `3.10.0`.

### 2026-05-31: Full subscription field display (ChatGPT + Claude)

**What**: New shared `QuotaNote` (label/value) on `SubscriptionQuotaReport` plus a recursive `JSONValue` (`TokenTorchCore/Utilities/JSONValue.swift`) for undocumented nested fields. ChatGPT/Codex now surfaces everything from `/wham/usage` except the user-excluded fields (`user_id`, `account_id`, `email`, `code_review_rate_limit`, `referral_beacon`, `rate_limit_reset_credits`, `approx_local_messages`, `approx_cloud_messages`): `additional_rate_limits[]` become per-model windows (`<limit_name> (5h)/(7d)`), and `rate_limit.allowed`/`limit_reached`, `credits.unlimited`/`overage_limit_reached`, `spend_control.{reached,individual_limit}`, `rate_limit_reached_type`, and `promo` (flattened) become notes. Claude surfaces `extra_usage.is_enabled` as a note (still excluding `disabled_reason`/`currency`). Notes render in both the menu (`costRow`) and CLI.

**Why**: Complete the subscription field display for both providers per the user's keep/exclude lists.

**How**: `QuotaModels.swift` (`QuotaNote`, `notes`), `JSONValue.swift`, `CodexQuotaProvider.swift` (removed `code_review_rate_limit` window per exclusion), `ClaudeQuotaProvider.swift`, `MenuBuilder.swift`, `TerminalDisplay.swift`. Also fixed two Claude reset-time bugs: `ClaudeUsageWindow` lacked a `resets_at` CodingKey (always nil → "resets unknown"), and `QuotaHelpers.parseRFC3339UTC` now handles fractional/microsecond precision (strips sub-second digits as a fallback). Tests added for ChatGPT notes/windows, Claude notes/exclusions, and fractional-seconds parsing. Version `3.9.0`.

### 2026-05-31: Display currency + expanded Claude usage fields

**What**: New `DisplayCurrency` (USD/EUR) + `CurrencyConverter` (`TokenTorchCore/Utilities/DisplayCurrency.swift`). General-tab popup persists `ProviderPreferences.displayCurrency` (default = locale currency, USD fallback); CLI gains `-c/--currency`. All monetary output in the menu and CLI converts via the built-in USD<->EUR rate (native passthrough otherwise). Claude `mapUsage` now surfaces every window the API returns (`seven_day_sonnet`, `seven_day_cowork`, `seven_day_oauth_apps`, and codenames) plus `extra_usage.utilization`; `extra_usage.disabled_reason` and the standalone `currency` are not displayed (currency is kept internally for conversion). Added a non-Cursor credits row to the menu. `CreditsInfo.utilizationPercent` added.

**Why**: Users in non-USD regions need amounts in their own currency, and the Claude API exposes more meters than were shown. Confirmed source currencies: USD for Cursor/Anthropic org/OpenAI org/ChatGPT credits; EUR (account-dependent) for Claude credits.

**How**: `DisplayCurrency.swift`, `ProviderPreferences.swift` (backward-compatible decode), `QuotaModels.swift`, `ClaudeQuotaProvider.swift`, `GeneralSettingsViewController.swift`, `MenuFormat.swift`, `ReportLabels.swift`, `MenuBuilder.swift`, `StatusItemController.swift`, `AppActions.swift` (`tokenTorchDisplayChanged`), `TerminalDisplay.swift`, `TokenTorchCLI.swift`. Tests for converter/format/legacy-prefs/Claude windows. Version `3.8.0`.

### 2026-05-31: Advanced settings — Reset Keychain

**What**: New **Advanced** tab in Settings with a destructive **Reset Keychain…** button (confirmation alert) that deletes every Token Torch-owned Keychain item. `TokenTorchKeychainMaintenance.resetTokenTorchKeychain()` → `KeychainReader.deleteItems(withServicePrefix:)` enumerates generic passwords attributes-only (no ACL prompt) and deletes only those whose service starts with `AppBrand.keychainServicePrefix` (`com.tokentorch.`) — i.e. admin keys (`com.tokentorch.keys.*`) and imported vendor OAuth copies (`com.tokentorch.vendor.*`).

**Why**: Users need a safe escape hatch to clear stale/broken stored credentials (e.g. an expired imported copy) in one action. Strict service-prefix filtering guarantees vendor-owned logins (Claude Code, Codex, Cursor) are never touched.

**How**: `AppBrand.swift` (`keychainServicePrefix`), `KeychainReader.deleteItems`, `TokenTorchKeychainMaintenance.swift`, `AdvancedSettingsViewController.swift`, `SettingsWindowController.swift` (+`SettingsStyle`), `project.pbxproj`; test `keychainResetTargetsOnlyTokenTorchServices`. Version `3.7.0`.

### 2026-05-31: Read all Keychain items per vendor service (freshest wins)

**What**: `KeychainReader.readAllGenericPasswords(service:allowUI:)` returns every item for a service by first enumerating accounts via an **attributes-only** query (no ACL prompt), then reading each item individually. Claude vendor reads (`importClaudeSessionFromVendor`, `loadClaudeSessionDirect`) gather all candidates across services/accounts and pick the freshest via `VendorCredentialsReader.freshest(_:)`.

**Why**: Claude Code stores its OAuth under account = the macOS username, and a stale leftover item from the old *burn* app sat under the **same** vendor service (`Claude Code-credentials-<hash>` / account `burn`). The old single-item read (`kSecMatchLimitOne`, service only) returned an arbitrary match — the stale one — so even after a fresh `claude /login`, Reset kept importing the expired token into Token Torch's copy. A single `kSecMatchLimitAll` + `kSecReturnData` read fails outright ("Keychain read failed") when the matches have different access ACLs (the live item is owned by Claude Code, the leftover by burn), so the read must enumerate then fetch per item. Choosing the latest expiry fixes it without requiring the user to delete the leftover. (No current code writes to vendor services; the `burn` item is a legacy artifact.)

**How**: `KeychainReader.swift`, `VendorCredentialsReader.swift`; test `freshestPrefersLaterExpiryOverStaleSameServiceItem`. Version `3.6.3`.

### 2026-05-31: Fail fast on expired vendor tokens

**What**: `QuotaHTTP.requireUsableSession(_:provider:vendorAction:)` throws the precise `quotaSessionExpired` ("Re-login…") message when the loaded access token is already expired. Each quota provider (`Claude`/`Codex`/`Cursor`) calls it right after loading the session, before any API request.

**Why**: Token Torch is read-only and never refreshes vendor tokens. With an expired token (e.g. Claude Code's Keychain token left stale because Claude Code hasn't run), the usage call returned 401 and the retry churn then tripped a 429 — surfacing a confusing dual "rate limit / login" error. **Reset** only re-copies the same expired token, so it can't help; the user must refresh the vendor app (run Claude Code / `/login`) first. Short-circuiting avoids the doomed call and shows a single accurate message.

**How**: `HTTPClient.swift` (`QuotaHTTP`), `Claude/Codex/CursorQuotaProvider.swift`; tests in `TokenTorchCoreTests`. Version `3.6.1`.

### 2026-05-31: Non-interactive startup + settings-gated credential access

**What**: Startup and timer refreshes are now non-interactive: vendor Keychain imports only prompt on explicit user action (manual Refresh, Settings → Reset credentials). An `interactive` flag threads through `VendorCredentialsReader.import*FromVendor(allowUI:)`, `VendorCredentialImporter` (`ensureImported`/`importAndSave`/`importFromVendor`/`resetAndReimport`/`reimportAfterAuthFailure`/`ensureImportedForEnabledProviders`), `UsageOrchestrator.fetchAll/fetchProvider`, the three quota providers' `fetch`, and `MenuBarViewModel.refresh(interactive:)`. When a non-interactive import has no silent source, it surfaces `TokenTorchError.needsAuthorization` → new `ProviderReport.needsAuthorization` → a "Click Refresh to authorize Keychain access." notice row (not a red error). `CredentialStoreMigration.migrateFromBurnIfNeeded` now migrates preferences first, then only migrates vendor OAuth for `subscriptionQuotaEnabled` providers and admin keys for `orgBillingEnabled` providers. `ensureImported` dedupes the copy read to a single `load` + usability check.

**Why**: Debug rebuilds change the app signature, invalidating the saved copy's Keychain ACL and triggering a re-import prompt per enabled provider on every launch. Background reads must never prompt, and only credentials for enabled providers should ever be touched.

**Note**: Repeated debug-time prompts stem from ad-hoc signing changing app identity. Use a stable signing identity (consistent Development Team) for Debug builds so the Token Torch copy persists across rebuilds.

**How**: `TokenTorchError.swift`, `VendorCredentialsReader.swift`, `VendorCredentialImporter.swift`, `UsageOrchestrator.swift`, `ProviderReport.swift`, `Claude/Codex/CursorQuotaProvider.swift`, `CredentialStoreMigration.swift`, `MenuBuilder.swift`, `UsageMenuItemViews.swift`, `ReportLabels.swift`, `ProviderIcons.swift`, `MenuBarViewModel.swift`, `ProviderSettingsViewController.swift`; tests in `TokenTorchCoreTests`. Version `3.6.0`.

### 2026-05-26: Rebrand burn → Token Torch

**What**: Full product rebrand: `BurnCore` → `TokenTorchCore`, `burn-cli` → `token-torch-cli`, bundle ID `com.panjas.tokentorch`, Keychain `com.tokentorch.*`, app `Token Torch.app`, `AppBrand` constants, `CredentialStoreMigration` from legacy `com.burn.*`.

**Why**: New product name and identity; preserve existing Keychain data via one-time migration.

**How**: SPM/Xcode/docs rename; CLI version `3.5.0`. Repo folder `burn-swift` unchanged.

### 2026-05-26: token-torch release build script

**What**: `Sources/token-torch-app/build.sh` archives `token-torch` (Release), exports with `ExportOptions.plist` (Developer ID, `com.panjas.tokentorch`), optional `--notarize` via `TokenTorch-Notarize` keychain profile.

**Why**: Port senor-particle direct-distribution workflow; replace senor-particle names in copied scripts.

**How**: `build.sh`, `ExportOptions.plist`. Docs in AGENTS.md build section.

### 2026-05-26: token-torch startup wiring

**What**: `main.swift` top-level entry retains `AppDelegate` strongly (`nonisolated(unsafe)` global), sets `.accessory` activation policy before `run()`, and drops `@MainActor` on `AppDelegate` so `NSApplicationDelegate` callbacks run. Debug builds set `ENABLE_DEBUG_DYLIB = NO` so `_main` lives in the app executable (avoids blank debug stub). Status icon falls back to `flame.fill` SF Symbol like SwiftUI.

**Why**: Weak delegate + debug dylib stub could prevent `applicationDidFinishLaunching` from installing `NSStatusItem`; menu bar showed nothing.

**How**: `main.swift`, `AppDelegate.swift`, `ProviderIcons.swift`, `project.pbxproj`. Version `3.3.2`.

### 2026-05-26: token-torch AppKit NSMenu migration

**What**: Replaced SwiftUI `MenuBarExtra` with `NSApplicationDelegate`, `NSStatusItem.menu`, and custom-view `NSMenuItem`s for usage (`MenuBuilder`, `UsageMenuItemViews`). Settings use `NSTabView` + AppKit view controllers. No SwiftUI in token-torch.

**How**: Split `BurnApp.swift` into `AppDelegate.swift`, `MenuBar/`, `Settings/`. Version `3.3.0`.

### 2026-05-26: Menu bar Refresh command row

**What**: Removed the header refresh toolbar button; added a **Refresh** row (⌘R) above **Settings…** in the menu bar panel. Disabled while loading.

**How**: `BurnApp.swift`. Version `3.2.15`.

### 2026-05-26: Menu bar status icon uses cursor.pdf

**What**: `MenuBarIcon` loads `Pictures/cursor.pdf` for the menu bar extra label; falls back to `flame.fill` if missing.

**How**: `BurnApp.swift`. Version `3.2.14`.

### 2026-05-26: Menu bar status icon uses brain SF Symbol

**What**: `MenuBarStatusIcon` used `Image(systemName: "brain")` briefly; reverted to cursor.pdf.

**How**: `BurnApp.swift`. Version `3.2.13`.

### 2026-05-26: Expand README for end users

**What**: Rewrote `README.md` with mission statement, provider matrix, full CLI examples (aliases, dates, scope), quota credential sources, repo layout, security notes, and link to `AGENTS.md`.

**Why**: Initial README was sparse; user-facing docs should stand alone without reading AGENTS.md.

**How**: `README.md` only (no version bump).

### 2026-05-26: Move token-torch to Sources/

**What**: Relocated `token-torch/` → `Sources/token-torch/`. Updated Xcode local package reference (`../..`), Pictures PDF paths (`../../Pictures/`), and docs.

**Why**: Consolidate all source targets under `Sources/` alongside TokenTorchCore and token-torch-cli.

**How**: `project.pbxproj`, `README.md`, `AGENTS.md`. Version bump to `3.2.11`.

### 2026-05-26: Swift-only workspace documentation

**What**: Rewrote `AGENTS.md` and `README.md` for the Swift-only repo layout (`Package.swift` at root). Removed legacy dual-language and parity-diff documentation. Updated `VendorCredentialStrategy` comment.

**Why**: Project is fully Swift; documentation should match the codebase.

**How**: Docs rewrite; version bump to `3.2.10`.

### 2026-05-26: Quota-enabled guard before subscription credential import

**What**: `VendorCredentialImporter.ensureImported(provider:quotaEnabled:)` returns immediately when subscription quota is disabled for that vendor. Menu bar import runs inside `UsageOrchestrator.fetchProvider` only in the subscription-quota branch.

**Why**: Disabled providers must not trigger vendor Keychain/file reads or burn copy checks on refresh.

**How**: `VendorCredentialImporter.swift`, `UsageOrchestrator.swift`; tests in `TokenTorchCoreTests`. Version `3.2.9`.

### 2026-05-26: Subscription credential copy model

**What**: Menu bar app imports vendor OAuth into Token Torch-owned Keychain (`com.tokentorch.vendor.*`) once per provider; routine quota refresh reads only burn's copy. CLI uses `VendorCredentialStrategy.directVendorRead`.

**Why**: Cross-app vendor Keychain reads triggered macOS login prompts on every menu refresh.

**How**: `TokenTorchVendorCredentialStore`, `VendorCredentialImporter`, `VendorCredentialStrategy`; `UsageOrchestrator(credentialStrategy: .tokenTorchOwnedCopy)` in token-torch. Version `3.2.8`.

### 2026-05-26: Vendor Keychain via SecItemCopyMatching

**What**: **TokenTorchCore** reads and writes all Keychain data via `KeychainReader` — no `/usr/bin/security` subprocess.

**Why**: Shelling out to the `security` CLI is a security concern and often triggers repeated macOS password prompts.

**How**: `Sources/TokenTorchCore/Credentials/KeychainReader.swift`. Version `3.2.8`.

### 2026-05-26: token-torch Xcode project

**What**: macOS app target (`com.panjas.tokentorch`, `LSUIElement`, entitlements). Links local **TokenTorchCore** from `Package.swift`.

**How**: `Sources/token-torch/token-torch.xcodeproj`; `xcodebuild -scheme token-torch build`.

### 2026-05-26: Rename CLI target to token-torch-cli

**What**: Executable target and ArgumentParser `commandName` is `token-torch-cli`.

**How**: `Sources/token-torch-cli/`, `Package.swift`.

### 2026-05-26: Collapse BurnDisplay into token-torch-cli

**What**: Terminal formatting in `Sources/token-torch-cli/` only (`TerminalDisplay`, `TableRenderer`, `PageProgress`, `ScopeFormatting`, `ANSIColor`).

**Why**: Display is CLI-only UI, not a reusable library.

### 2026-05-26: Read-only quota credentials

**What**: No OAuth token refresh or writes to vendor credential stores. On 401/403, burn tells the user to re-login in the vendor tool.

**Why**: Writing back to shared Keychain/files/SQLite can rotate refresh tokens and break vendor tools.

### 2026-05-26: Personal subscription quota (`--quota`)

**What**: Claude Code, ChatGPT/Codex, and Cursor subscription quota reporting via local OAuth on macOS.

**Why**: Users need rate-limit windows and plan consumption alongside org billing.

**How**: `ClaudeQuotaProvider`, `CodexQuotaProvider`, `CursorQuotaProvider`; undocumented APIs per [OpenUsage docs](https://github.com/robinebers/openusage). Version `3.1.0`.

### 2026-05-26: Cursor separate Auto vs API quota meters

**What**: Individual plans display `totalPercentUsed`, `autoPercentUsed`, and `apiPercentUsed` as separate non-additive pools.

**Why**: Cursor bills Auto + Composer and API agent usage separately.

### 2025-11-11: AGENTS.md as Primary Instructions

**What**: Established AGENTS.md as the main development guide for humans and AI agents.

**How**: Single source of truth for architecture, features, and development guidelines.

### 2026-07-22: Derive Copilot monthly quota period

**What**: Copilot now displays a **Quota period** derived as the UTC calendar month preceding its next monthly quota reset. It no longer combines `assigned_date` with `quota_reset_date_utc` as a billing cycle.

**Why**: `assigned_date` is the persistent seat-assignment timestamp, so pairing it with a later monthly reset could falsely display a multi-month billing cycle.

**How**: `CopilotQuotaProvider`, `MenuFormat`, `MenuBuilder`, regression test, README. Version `5.8.3`.

### 2026-07-31: Set empty Anthropic API key for Claude repair

**What**: Claude repair now invokes the configured CLI with `ANTHROPIC_API_KEY=""` instead of unsetting the variable before `claude -p "/usage"`.

**Why**: The explicit empty-value invocation is the required Claude Code subscription-auth behavior.

**How**: `ClaudeCredentialRepair`, focused shell test, Settings copy, README. Version `5.8.4`.

### 2025-10-05 (v0.1.0, initial setup)

- initial AGENTS.md setup
- established core coding standards and conventions
- defined repository structure and governance principles
