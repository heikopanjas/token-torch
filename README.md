# Token Torch

macOS-native **Token Torch** helps you see where your LLM usage goes — before the invoice or rate limit does. It unifies **organization billing** (Anthropic and OpenAI Admin APIs) and **personal subscription quotas** (Claude Code, Codex, Cursor, GitHub Copilot) in one menu bar app.

Credentials stay on your Mac. Token Torch reads vendor OAuth and Admin keys **read-only** and never writes back to Claude Code, Codex, Cursor, or GitHub.

## What it does

| Provider | Org billing (Admin API) | Personal subscription quota |
| ---------- | ------------------------- | ---------------------------- |
| **Anthropic** | Billed costs per model from the Admin API cost report | Claude Code rate limits and plan usage |
| **OpenAI** | Completions usage + native billed costs aggregated by model | Codex / ChatGPT subscription limits |
| **Cursor** | Not available | Plan usage (Auto, API, total meters) |
| **GitHub Copilot** | Not available | AI Credits and monthly quotas via fine-grained PAT |

Org-wide usage is the default in Settings. Scope Anthropic org billing to a workspace or OpenAI org billing to a project from the provider settings tabs.

Display currency (USD/EUR), VAT deduction, provider order, and enable/disable are configured in **Settings → General**.

Plan prices in EUR are the vendors' own euro list prices with VAT included, as on their German pricing pages (for example Claude Ultra €214.20 and ChatGPT Plus €23), not converted dollar prices. With **Automatically deduct VAT** on they show net. VAT is only deducted in EUR: US prices exclude tax, so with USD selected the checkbox is disabled and no dollar amount is reduced. Copilot bills in dollars only, so its price is converted. Anthropic org costs come from Anthropic's daily cost report, so today's costs appear only after the UTC day ends. On the first day of a month there are no costs to show yet.

## Requirements

- macOS 15+ (Apple Silicon)
- Xcode 16+ with Swift 6.2 toolchain (full Xcode required for `./build.sh` release builds)

## Build

From the repository root:

```bash
./build.sh                  # debug build → .build/Products/Debug/
./build.sh --release        # clean, archive + export to .build/export/
./build.sh --release --notarize   # clean, submit and staple (requires notarytool profile Panjas-Notarize)
```

Or open the Xcode project:

```bash
open token-torch.xcodeproj
xcodebuild -scheme token-torch -configuration Debug build
```

The release version lives in `VERSION` at the repository root. Local release builds and CI pass that value into the app `MARKETING_VERSION`.

If `xcodebuild` is missing, `./build.sh` prints how to point `xcode-select` at Xcode. `--notarize` requires `--release`.

### GitHub Actions

- `.github/workflows/build.yml` runs signed release builds on pushes and pull requests for `develop` and `feature/**`, uploads the exported app zip, and creates a GitHub prerelease on non-PR runs.
- `.github/workflows/release.yml` runs signed release builds, Apple notarization, stapling, verification, and artifact upload on pull requests to `main`, and builds and validates the signed Sparkle appcast. On pushes to `main`, it creates the `v$(cat VERSION)` GitHub release after notarization succeeds, uploads the update archive to the `sparkle-updates` prerelease, and then deploys `appcast.xml` to GitHub Pages.
- Both workflows use the repository-wide `github.run_id` as the build number (`CFBundleVersion`), so prerelease and release builds share one increasing sequence for Sparkle.
- Both workflows generate `CHANGELOG.md` and `BILL_OF_MATERIALS.md` and include them inside the release zip.
- Both workflows use the `macos-26` GitHub runner image for the current Xcode/Swift toolchain.

Required repository secrets: `APPLE_CERTIFICATE_P12_BASE64`, `APPLE_CERTIFICATE_PASSWORD`, and `APPLE_SIGNING_IDENTITY` for signing, plus `APPSTORE_CONNECT_KEY_ID`, `APPSTORE_CONNECT_ISSUER_ID`, and `APPSTORE_CONNECT_KEY_P8_BASE64` (an App Store Connect API key) for notarization and `SPARKLE_ED_PRIVATE_KEY` for signing the update feed in the release workflow. The team ID comes from `exportOptions.plist`.

### One-time Sparkle setup

The update signing key lives in the login keychain under the account `com.panjas.tokentorch`; its public key is `SUPublicEDKey` in `token-torch/Info.plist`. Never replace it without a migration plan: installed copies trust only that key.

1. Resolve packages once (`./build.sh`) so Sparkle's tools exist in `.build/SourcePackages/artifacts/sparkle/Sparkle/bin/`.
2. `generate_keys --account com.panjas.tokentorch` creates the key and prints the public key.
3. `generate_keys --account com.panjas.tokentorch -x <file>`, then `gh secret set SPARKLE_ED_PRIVATE_KEY < <file>`, and delete the file. Keep an encrypted offline backup.
4. Set GitHub Pages to use **GitHub Actions** as its source, then add `main` to the deployment branches of the `github-pages` environment (Settings → Environments). GitHub only adds the default branch, `develop`. The feed is `https://heikopanjas.github.io/token-torch/appcast.xml`.

## Token Torch (menu bar app)

Menu bar app (Xcode): `Token Torch.app`, code signing, `LSUIElement` for menu-bar-only UI. Bundle ID: `com.panjas.tokentorch`.

Every row that states a percentage of a cap — the Claude Code and Codex limit windows, Cursor's three meters, Copilot's **Monthly window**, and the credits rows that print `(x% used)` — carries a 2px usage bar underneath. The bar fills to the used share and changes color as it climbs: light green below 50%, dark green below 75%, orange below 87%, light red below 95%, dark red at or above 95%. Rows without a cap (Codex's credit balance, **Extra usage**, org billing costs) have no bar, and neither do rows below 1% used.

Token Torch can post a desktop notification when one of those rows climbs into the orange or red bands, so you don't have to keep the menu open to notice — **Notify when a usage limit runs high** on the Notifications settings tab (on by default), with a **Starting at** choice of Orange (75%) or Red (87%). It alerts once per band as usage climbs past the starting one, stays quiet while a row holds steady, and re-arms if the row falls back to a lower band (e.g. after its window resets). A row hidden by a display preference (Fable, additional model limits, Cursor's value rows) or a disabled provider never alerts.

**Settings** toolbar:

- **General** — **Start at login**, refresh interval, display currency (USD/EUR), **VAT rate (%)**, **Automatically deduct VAT**, **Menu bar icon**, and a **Providers** table for the six menu views (Claude Code, Anthropic API, Codex, OpenAI Platform, Cursor, Copilot): drag rows to reorder, use **Enabled** to turn each view on or off
- **Claude / Codex / Cursor** — reset imported subscription credentials; Claude repair can ask Claude Code to update its own login, then re-import the updated token into Token Torch; Claude and Codex tabs also include an Admin API key field
- **Claude** — optional **Automatically repair credentials in the background** (off by default; when on, repair also runs on startup/timer refreshes via `CLAUDE_CONFIG_DIR=… ANTHROPIC_API_KEY="" claude -p "/usage"` in a controlling terminal and may prompt for Keychain access — manual Refresh always repairs on auth failure), optional **Notify me when background credential repair fails** (on by default; desktop notification on automatic repair failure only), an optional **Claude CLI path** (point at the `claude` executable when it is not found on the login PATH; leave blank to auto-detect on PATH, then in `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin` and `/usr/local/bin`), and optional **Show Fable usage** (off by default) to reveal the weekly Fable sub-cap row
- **Codex** — optional **Show additional model usage** (e.g. Codex Spark, GPT-6 Astra); extra usage credits are shown as a plain credit count (the API reports no money value), and available rate-limit reset credits appear when the API reports them
- **Cursor** — optional **Show Total usage value and Bonus** (off by default) to reveal Cursor's opaque value-framing rows; quota meters and Credits are always shown
- **Copilot** — GitHub Personal Access Token field with setup guidance
- **Notifications** — **Notify when a usage limit runs high** (on by default) and a **Starting at** choice of Orange (75% used) or Red (87% used)
- **Advanced** — **Reset Keychain…** deletes all Token Torch-owned Keychain items (`com.tokentorch.*`); vendor logins are not touched
- **Info** — app icon, version and build, and copyright (**About…** in the menus opens this tab), plus updates: **Check for Updates…**, **Automatically check for updates**, and **Automatically download and install updates**

The app imports vendor OAuth into Token Torch-owned Keychain (`com.tokentorch.vendor.*`) once per provider, so routine refresh reads only Token Torch's copy. When a vendor Keychain fallback is needed, Token Torch invokes the timeout-bound `/usr/bin/security find-generic-password` tool for Claude Code, Codex, and Cursor secrets; file and SQLite sources remain preferred. This changes the requesting identity to Apple's `security` tool, but the tool cannot suppress authorization UI, so startup/timer imports may still show a Keychain dialog. Claude Code repair checks the same sources, then launches one `/bin/zsh` process in a controlling-terminal pseudo-terminal (PTY) that runs `claude -p "/usage"` with `ANTHROPIC_API_KEY=""` and the imported profile's `CLAUDE_CONFIG_DIR`, so Claude Code refreshes that profile (not a different default config). For the default `Claude Code-credentials` item, the variable is unset, because Claude Code hashes any non-empty `CLAUDE_CONFIG_DIR`, including `~/.claude`, into a different Keychain item. The config directory, empty-key assignment, and Claude invocation therefore share the same process and environment. If repair fails, secret-safe diagnostics plus redacted terminal output are kept only with the in-memory error and shown in the menu's copyable error row; they are not added to desktop notifications, parsed, or used for Token Torch usage display. To diagnose a failing repair, run `defaults write com.panjas.tokentorch tokentorch.claudeRepairLogEnabled -bool true`. Each attempt is then logged, without token values, to `~/Library/Logs/Token Torch/claude-repair.log`, including Claude Code's own debug log for the run. The log is off by default; `defaults delete com.panjas.tokentorch tokentorch.claudeRepairLogEnabled` turns it off again. Repair runs on manual Refresh always, and on automatic refreshes only when **Automatically repair credentials in the background** is enabled on the Claude tab. On first launch, Token Torch requests notification permission; when granted, a welcome notification confirms alerts are enabled. Background repair failures can post a desktop notification when **Notify me when background credential repair fails** is enabled, and usage-threshold alerts (above) can post one when **Notify when a usage limit runs high** is enabled. On first launch after upgrading from **burn**, `CredentialStoreMigration` copies legacy `com.burn.*` Keychain entries.

### Updates

Release builds update themselves with [Sparkle](https://sparkle-project.org). On the second launch Sparkle asks whether it may check automatically; the Info tab changes that choice later. A new version found in the background is announced with a desktop notification, and clicking it shows the update. Updates and the feed are EdDSA-signed and verified before installation. Version 5.14.0 is the first release with updates, so earlier versions need one manual install. Development (Debug) builds never check for updates.

### Quota credential sources (macOS)

| Tool | Where Token Torch looks (read-only) |
| ------ | ------------------------------------- |
| Claude Code | `$CLAUDE_CONFIG_DIR/.credentials.json`, `~/.config/claude/.credentials.json`, `~/.claude/.credentials.json`, then Keychain `Claude Code-credentials-<hash>` / `Claude Code-credentials` |
| Codex | `~/.codex/auth.json`, `CODEX_HOME`, `~/.config/codex`, Keychain `Codex Auth` |
| Cursor | `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`, Keychain `cursor-access-token` |
| GitHub Copilot | Fine-grained PAT pasted in Settings |

**Copilot PAT:** create a fine-grained personal access token at [github.com/settings/personal-access-tokens](https://github.com/settings/personal-access-tokens) with Account permission **Copilot requests (Read-only)**. Classic `ghp_` tokens are rejected (HTTP 401).

Quota APIs are undocumented and may change. Reference: [OpenUsage provider docs](https://github.com/robinebers/openusage/tree/main/docs/providers).

Codex 5-hour and 7-day windows are classified from each `/wham/usage` window's `limit_window_seconds` (`18000` and `604800`) rather than assuming `primary_window` and `secondary_window` always have fixed meanings. This keeps weekly-only responses correct when Codex moves the remaining weekly limit into the primary slot; payloads without a recognized duration retain the historical positional fallback.

Claude Code's weekly **Fable** limit has no top-level `seven_day_*` key. The `/api/oauth/usage` response reports it only as a `weekly_scoped` entry in the `limits` array, identified by `scope.model.display_name`; the array's `session` and `weekly_all` entries restate `five_hour` and `seven_day` and are ignored. The **Fable share of 7-day limit** row is off by default; enable **Show Fable usage** on the Claude tab to display it. It then sits directly below the 7-day window and stays visible before the window starts, when Anthropic reports `percent` 0 with a null reset. Fable is not a separate allowance: it draws from the same weekly limit as every other model (on Max, up to half of it), so the row reports how much of that scoped share is spent rather than an additional pool. The label says so explicitly because two stacked percentages otherwise read as independent budgets.

If you claimed the Claude Code cloud sessions launch credit ($100 on Pro, $250 on Max), a **Cloud session credit** row shows how much of it is spent, e.g. `$0.00/$250.00 (0% used)`, in your display currency, with a usage bar and the credit's expiry date. The credit is never reduced by **Automatically deduct VAT**, because it's granted to you rather than a price that includes VAT. The API reports it under the codename `iguana_necktie`, and it disappears once the API stops returning it. Token Torch also asks the usage API for Claude's one-off rate-limit reset grants (for example a model-launch promo). When any remain, a **Rate limit resets** row shows how many are available, with the next one's expiry as a caption underneath, like the cloud session credit. Resets that refill only what Fable used are marked, e.g. `3 available (Fable only)`. The **Extra usage** row comes before **Rate limit resets** and reads `enabled`, `enabled, limit reached`, or `disabled`, which includes extra usage you turned off yourself.

Codex plans use OpenAI's current names: **Pro 100**, **Pro 200**, and **Pro 500** (formerly Pro Lite and Pro), plus **Business Premium**. Claude plans read **Pro**, **Max**, and **Ultra** (formerly Max 5x and Max 20x). Copilot plans read **Free**, **Student**, **Pro**, **Pro+**, **Max**, **Business**, and **Enterprise**. A verified Ultra account has no 5-hour limit, so its menu has no 5-hour row. Codex's **Extra usage** row shows your credit balance (e.g. `250 credits`), or `disabled` when you hold no credits, and comes before **Rate limit resets**. That row adds how many resets are usable right now (`applicable_available_count`, e.g. `3 available, 1 usable now`) when that number is above 0. It's 0 whenever no window has usage that a reset would clear, so the row then just reads `3 available`. When Codex reports an expiry date for your resets, the next one appears as a caption underneath, like Claude's. On Business and Enterprise seats with a monthly budget, a **Spend limit** row shows the share used and its reset date. Codex also lists gated models outside its regular lineup (currently `gpt-6-astra`) under `model_usage`. With **Show additional model usage** on, the ones you can use appear in an **Additional models** row, and one that is unavailable gets its own row with the date it becomes available, when Codex reports one. Copilot's overage appears as **Extra usage** (`enabled` / `disabled`), and while it is enabled the AI Credits group also shows an **Extra usage limit** row (`overage_entitlement`). Organization-managed Copilot seats that report no quota percentage now show **AI Credits used** with your own usage instead of "Usage not exposed for this plan".

The Copilot section starts with a **Monthly window** row like the Claude and Codex windows: percent used, the monthly reset as a caption, and a usage bar. Below it, **Entitlement**, **Usage**, and the **Extra usage** rows state amounts in credits. On the Free plan, the chat and completions quotas appear as **Chat (monthly)** and **Completions (monthly)** with plain counts and no **Extra usage** rows, and there is no **Monthly window**, because Free includes no AI credits. The reset date is Copilot's next monthly quota reset; its persistent `assigned_date` seat-assignment timestamp is not used.

### Capturing live usage responses

To see exactly what the usage APIs return, launch the app binary with `--capture-usage-responses <directory>`:

```bash
".build/Products/Debug/Token Torch.app/Contents/MacOS/Token Torch" --capture-usage-responses docs
```

Token Torch fetches Claude Code, Codex, and Copilot usage the same way a background refresh does (using its own credential copies and the Copilot PAT from Settings), writes each raw response body to `claude-code-usage-response.json`, `codex-usage-response.json`, and `copilot-usage-response.json` in that directory, plus the response headers in a matching `*.headers.json` file, then exits without opening the menu bar UI. Bodies are only re-indented: keys, values, and number formatting are unchanged. `Set-Cookie` headers are always left out. The exit status is non-zero if any provider fails, and that provider's error is printed. If a provider reports that it needs authorization, open Token Torch, choose **Refresh** once, then run the capture again. **The files contain your email address and account IDs.** Replace them before committing to `docs/`.

## Architecture

| Target | Role |
|--------|------|
| **Token Torch** | AppKit menu bar app; includes Core sources (providers, credentials, orchestration) and AppKit UI |

UI code never calls vendor URLs directly — only `UsageOrchestrator` and settings stores.

### Repository layout

```
token-torch/               # App UI + Core/ (domain logic)
token-torch-tests/
token-torch.xcodeproj
docs/                      # Reference usage API responses and unused-field notes
pictures/                  # Provider icon PDFs
exportOptions.plist        # Developer ID export (release builds)
VERSION                    # Release version source of truth
```

### Credential stores

| Store | Purpose |
| ------- | --------- |
| `VendorCredentialsReader` / `VendorCredentialImporter` | Read-only import from vendor Keychain/files for subscription quota |
| `TokenTorchVendorCredentialStore` | Token Torch-owned OAuth copies (`com.tokentorch.vendor.*`) for silent menu bar refresh |
| `AppKeychainStore` | User-entered Admin keys (`com.tokentorch.keys.<provider>.adminKey`); Copilot PAT |

## Tests

```bash
xcodebuild test -scheme token-torch -configuration Debug -destination 'platform=macOS,arch=arm64'
```

Offline unit tests cover mappers, dates, redaction, credential guards, in-memory credential-store round trips, and subprocess timeout/cancellation/output handling. Live quota tests require macOS vendor logins and a Copilot PAT.

## Security

- Never commit API keys, OAuth tokens, or PATs
- User-visible errors are redacted via `Redaction`
- Quota mode does not refresh or write vendor credentials; on 401/403, re-login in the vendor tool (or replace the Copilot PAT)
- Vendor-owned Keychain secret reads use timeout-bound `/usr/bin/security` subprocesses during automatic and interactive imports. Security.framework remains responsible for Token Torch-owned reads, all writes/deletes, and metadata-only enumeration. Token Torch never writes vendor-owned credentials.

## Development

See [AGENTS.md](AGENTS.md) for architecture details, conventions, and agent workflow.
